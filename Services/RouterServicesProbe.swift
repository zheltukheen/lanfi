import Darwin
import Foundation
import LanFiCore

/// Runs read-only LAN probes for router services: UPnP IGD discovery and
/// description/SOAP reads, NAT-PMP external-address request (opcode 0) and PCP
/// ANNOUNCE (opcode 0). It never creates or removes a port mapping.
enum RouterServicesProbe {
    static func run() async -> RouterServicesReport {
        await Task.detached(priority: .utility) {
            let interfaces = lanInterfaces()
            let gateway = DefaultGateway.resolve()
            let igd = discoverIGD(interfaces: interfaces)
            let natPMP = probeNATPMP(gateway: gateway)
            let pcp = probePCP(gateway: gateway)
            return RouterServicesAnalyzer.report(
                interfaceNames: interfaces.map(\.name),
                gateway: gateway,
                igd: igd,
                natPMP: natPMP,
                pcp: pcp,
                at: Date())
        }.value
    }

    private struct LANInterface {
        let name: String
        let ipv4: String
    }

    private static func lanInterfaces() -> [LANInterface] {
        let report = SystemInterfaceScanner.scan()
        return report.interfaces.compactMap { item in
            guard item.isUp, item.kind != .loopback, item.kind != .tunnel, item.kind != .awdl,
                let address = item.ipv4.first?.address
            else { return nil }
            return LANInterface(name: item.bsdName, ipv4: address)
        }
    }

    // MARK: - SSDP / UPnP IGD

    private static func discoverIGD(interfaces: [LANInterface]) -> UPnPIGDInfo? {
        guard !interfaces.isEmpty else { return nil }
        var responses: [SSDPResponse] = []
        for item in interfaces {
            responses.append(contentsOf: ssdpSearch(interfaceIPv4: item.ipv4, timeout: 1.8))
        }
        var seen: Set<String> = []
        let unique = responses.filter { response in
            let key = response.usn ?? response.location ?? response.sourceIP
            return seen.insert(key).inserted
        }
        guard
            let response = unique.first(where: { isIGDResponse($0) && $0.location != nil })
                ?? unique.first(where: { isIGDResponse($0) })
        else { return nil }
        guard let location = response.location, let url = URL(string: location),
            let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
            RouterLocationPolicy.isLocal(url: url, sourceIP: response.sourceIP)
        else {
            return UPnPIGDInfo(
                sourceIP: response.sourceIP, location: response.location ?? "", friendlyName: nil,
                manufacturer: nil, modelName: nil, modelNumber: nil, udn: response.usn,
                serviceType: nil, controlURL: nil, externalIPAddress: nil, portMappings: [],
                mappingErrorCode: nil, mappingErrorText: nil, mappingEnumerationComplete: false)
        }
        guard let xml = fetchText(url, limit: 262_144, timeout: 4),
            var info = IGDDescriptionParser.parse(
                xml, sourceIP: response.sourceIP, location: url.absoluteString)
        else {
            return UPnPIGDInfo(
                sourceIP: response.sourceIP, location: url.absoluteString, friendlyName: nil,
                manufacturer: nil, modelName: nil, modelNumber: nil, udn: response.usn,
                serviceType: nil, controlURL: nil, externalIPAddress: nil, portMappings: [],
                mappingErrorCode: nil, mappingErrorText: nil, mappingEnumerationComplete: false)
        }
        guard let controlURL = info.controlURL, let serviceType = info.serviceType else {
            return info
        }
        let external = readExternalIP(controlURL: controlURL, serviceType: serviceType)
        let mappings = readPortMappings(controlURL: controlURL, serviceType: serviceType)
        info = UPnPIGDInfo(
            sourceIP: info.sourceIP, location: info.location, friendlyName: info.friendlyName,
            manufacturer: info.manufacturer, modelName: info.modelName,
            modelNumber: info.modelNumber, udn: info.udn, serviceType: info.serviceType,
            controlURL: info.controlURL, externalIPAddress: external,
            portMappings: mappings.entries, mappingErrorCode: mappings.errorCode,
            mappingErrorText: mappings.errorText,
            mappingEnumerationComplete: mappings.complete)
        return info
    }

    private static func isIGDResponse(_ response: SSDPResponse) -> Bool {
        let haystack = [response.searchTarget, response.usn, response.server]
            .compactMap { $0?.lowercased() }.joined(separator: " ")
        return haystack.contains("internetgatewaydevice")
            || haystack.contains("wanipconnection") || haystack.contains("wanpppconnection")
    }

    private static func ssdpSearch(interfaceIPv4: String, timeout: TimeInterval) -> [SSDPResponse] {
        let descriptor = socket(AF_INET, SOCK_DGRAM, 0)
        guard descriptor >= 0 else { return [] }
        defer { close(descriptor) }

        var local = in_addr()
        guard inet_pton(AF_INET, interfaceIPv4, &local) == 1 else { return [] }
        setsockopt(
            descriptor, IPPROTO_IP, IP_MULTICAST_IF, &local, socklen_t(MemoryLayout<in_addr>.size))
        var ttl: UInt8 = 2
        setsockopt(
            descriptor, IPPROTO_IP, IP_MULTICAST_TTL, &ttl,
            socklen_t(MemoryLayout<UInt8>.size))
        var receiveTimeout = timeval(tv_sec: 0, tv_usec: 200_000)
        setsockopt(
            descriptor, SOL_SOCKET, SO_RCVTIMEO, &receiveTimeout,
            socklen_t(MemoryLayout<timeval>.size))

        var destination = sockaddr_in()
        destination.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        destination.sin_family = sa_family_t(AF_INET)
        destination.sin_port = UInt16(1900).bigEndian
        guard inet_pton(AF_INET, "239.255.255.250", &destination.sin_addr) == 1 else { return [] }

        let requests = [
            "urn:schemas-upnp-org:device:InternetGatewayDevice:1",
            "urn:schemas-upnp-org:device:InternetGatewayDevice:2",
        ]
        for target in requests {
            let message = Data(
                """
                M-SEARCH * HTTP/1.1\r
                HOST: 239.255.255.250:1900\r
                MAN: "ssdp:discover"\r
                MX: 2\r
                ST: \(target)\r
                \r
                """.utf8)
            let bytes = [UInt8](message)
            _ = withUnsafePointer(to: &destination) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { address in
                    sendto(
                        descriptor, bytes, bytes.count, 0, address,
                        socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
        }

        let deadline = Date().addingTimeInterval(max(0.4, timeout))
        var responses: [SSDPResponse] = []
        while Date() < deadline {
            var buffer = [UInt8](repeating: 0, count: 8_192)
            var source = sockaddr_in()
            var sourceLength = socklen_t(MemoryLayout<sockaddr_in>.size)
            let received = withUnsafeMutablePointer(to: &source) { pointer in
                pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { address in
                    recvfrom(descriptor, &buffer, buffer.count, 0, address, &sourceLength)
                }
            }
            if received <= 0 {
                if errno == EAGAIN || errno == EWOULDBLOCK { continue }
                break
            }
            var address = source.sin_addr
            var nameBuffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
            guard inet_ntop(AF_INET, &address, &nameBuffer, socklen_t(nameBuffer.count)) != nil
            else { continue }
            let sourceIP = String(cString: nameBuffer)
            let text = String(decoding: buffer[0..<received], as: UTF8.self)
            if let response = SSDPParser.parseResponse(text, sourceIP: sourceIP) {
                responses.append(response)
            }
        }
        return responses
    }

    private static func readExternalIP(controlURL: String, serviceType: String) -> String? {
        guard
            let xml = soapCall(
                controlURL: controlURL, serviceType: serviceType, action: "GetExternalIPAddress",
                arguments: "")
        else { return nil }
        return IGDSoapParser.externalIPAddress(in: xml)
    }

    private static func readPortMappings(
        controlURL: String, serviceType: String
    ) -> (entries: [UPnPPortMapping], errorCode: Int?, errorText: String?, complete: Bool) {
        var entries: [UPnPPortMapping] = []
        for index in 0..<20 {
            let args = "<NewPortMappingIndex>\(index)</NewPortMappingIndex>"
            guard
                let xml = soapCall(
                    controlURL: controlURL, serviceType: serviceType,
                    action: "GetGenericPortMappingEntry", arguments: args)
            else {
                return (entries, nil, nil, false)
            }
            if let error = IGDSoapParser.error(in: xml) {
                if error.code == 713 { return (entries, nil, nil, true) }
                return (entries, error.code, error.text, false)
            }
            guard let mapping = IGDSoapParser.portMapping(in: xml) else {
                return (entries, nil, nil, false)
            }
            entries.append(mapping)
        }
        return (entries, nil, nil, false)
    }

    private static func soapCall(
        controlURL: String, serviceType: String, action: String, arguments: String
    ) -> String? {
        guard let url = URL(string: controlURL) else { return nil }
        let body = """
            <?xml version="1.0"?>
            <s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/">
            <s:Body><u:\(action) xmlns:u="\(serviceType)">\(arguments)</u:\(action)></s:Body>
            </s:Envelope>
            """
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 4)
        request.httpMethod = "POST"
        request.httpBody = Data(body.utf8)
        request.setValue("text/xml; charset=\"utf-8\"", forHTTPHeaderField: "Content-Type")
        request.setValue("\"\(serviceType)#\(action)\"", forHTTPHeaderField: "SOAPACTION")
        request.setValue("LanFi-RouterServices/1.0", forHTTPHeaderField: "User-Agent")
        let configuration = URLSessionConfiguration.ephemeral
        configuration.connectionProxyDictionary = [:]
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.timeoutIntervalForRequest = 4
        configuration.timeoutIntervalForResource = 6
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        let semaphore = DispatchSemaphore(value: 0)
        var result: String?
        let task = session.dataTask(with: request) { data, _, _ in
            if let data, data.count <= 131_072 {
                result = String(data: data, encoding: .utf8)
            }
            semaphore.signal()
        }
        task.resume()
        _ = semaphore.wait(timeout: .now() + 5)
        task.cancel()
        return result
    }

    private static func fetchText(_ url: URL, limit: Int, timeout: TimeInterval) -> String? {
        var request = URLRequest(
            url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        request.httpMethod = "GET"
        request.setValue("LanFi-RouterServices/1.0", forHTTPHeaderField: "User-Agent")
        let configuration = URLSessionConfiguration.ephemeral
        configuration.connectionProxyDictionary = [:]
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        configuration.timeoutIntervalForRequest = timeout
        configuration.timeoutIntervalForResource = timeout + 2
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        let semaphore = DispatchSemaphore(value: 0)
        var result: String?
        let task = session.dataTask(with: request) { data, response, _ in
            if let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode),
                let data, data.count <= limit
            {
                result = String(data: data, encoding: .utf8)
            }
            semaphore.signal()
        }
        task.resume()
        _ = semaphore.wait(timeout: .now() + timeout + 1)
        task.cancel()
        return result
    }

    // MARK: - NAT-PMP / PCP

    private static func probeNATPMP(gateway: String?) -> NATPMPResult {
        guard let gateway, IPv4Lookup.address(for: gateway) != nil else {
            return NATPMPResult(
                gateway: gateway ?? "", responded: false, externalIPv4: nil, resultCode: nil,
                error: nil)
        }
        guard let data = udpExchange(host: gateway, port: 5351, payload: Data([0, 0]), timeout: 1.5)
        else {
            return NATPMPResult(
                gateway: gateway, responded: false, externalIPv4: nil, resultCode: nil, error: nil)
        }
        return NATPMPResponseParser.parse(data, gateway: gateway)
            ?? NATPMPResult(
                gateway: gateway, responded: false, externalIPv4: nil, resultCode: nil, error: nil)
    }

    private static func probePCP(gateway: String?) -> PCPResult {
        guard let gateway, IPv4Lookup.address(for: gateway) != nil else {
            return PCPResult(
                gateway: gateway ?? "", responded: false, epoch: nil, resultCode: nil, error: nil)
        }
        var request = [UInt8](repeating: 0, count: 24)
        request[0] = 2
        guard
            let data = udpExchange(
                host: gateway, port: 5351, payload: Data(request), timeout: 1.5)
        else {
            return PCPResult(
                gateway: gateway, responded: false, epoch: nil, resultCode: nil, error: nil)
        }
        return PCPResponseParser.parse(data, gateway: gateway)
            ?? PCPResult(
                gateway: gateway, responded: false, epoch: nil, resultCode: nil, error: nil)
    }

    private static func udpExchange(
        host: String, port: UInt16, payload: Data, timeout: TimeInterval
    ) -> Data? {
        let descriptor = socket(AF_INET, SOCK_DGRAM, 0)
        guard descriptor >= 0 else { return nil }
        defer { close(descriptor) }
        var receiveTimeout = timeval(
            tv_sec: Int(timeout), tv_usec: Int32((timeout - floor(timeout)) * 1_000_000))
        setsockopt(
            descriptor, SOL_SOCKET, SO_RCVTIMEO, &receiveTimeout,
            socklen_t(MemoryLayout<timeval>.size))

        var destination = sockaddr_in()
        destination.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        destination.sin_family = sa_family_t(AF_INET)
        destination.sin_port = port.bigEndian
        guard inet_pton(AF_INET, host, &destination.sin_addr) == 1 else { return nil }
        let bytes = [UInt8](payload)
        let sent = withUnsafePointer(to: &destination) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { address in
                sendto(
                    descriptor, bytes, bytes.count, 0, address,
                    socklen_t(MemoryLayout<sockaddr_in>.size))
            }
        }
        guard sent == bytes.count else { return nil }

        var buffer = [UInt8](repeating: 0, count: 2_048)
        var source = sockaddr_in()
        var sourceLength = socklen_t(MemoryLayout<sockaddr_in>.size)
        let received = withUnsafeMutablePointer(to: &source) { pointer in
            pointer.withMemoryRebound(to: sockaddr.self, capacity: 1) { address in
                recvfrom(descriptor, &buffer, buffer.count, 0, address, &sourceLength)
            }
        }
        guard received > 0 else { return nil }
        var sourceAddress = source.sin_addr
        var nameBuffer = [CChar](repeating: 0, count: Int(INET_ADDRSTRLEN))
        guard inet_ntop(AF_INET, &sourceAddress, &nameBuffer, socklen_t(nameBuffer.count)) != nil
        else { return nil }
        guard String(cString: nameBuffer) == host else { return nil }
        return Data(buffer[0..<received])
    }
}
