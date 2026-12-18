import Foundation

struct UPnPPortMapping: Equatable, Sendable {
    let remoteHost: String?
    let externalPort: Int?
    let protocolName: String?
    let internalPort: Int?
    let internalClient: String?
    let enabled: Bool?
    let description: String?
    let leaseDuration: Int?
}

struct UPnPIGDInfo: Equatable, Sendable {
    let sourceIP: String
    let location: String
    let friendlyName: String?
    let manufacturer: String?
    let modelName: String?
    let modelNumber: String?
    let udn: String?
    let serviceType: String?
    let controlURL: String?
    let externalIPAddress: String?
    let portMappings: [UPnPPortMapping]
    let mappingErrorCode: Int?
    let mappingErrorText: String?
    let mappingEnumerationComplete: Bool

    var displayName: String {
        if let friendlyName, !friendlyName.isEmpty { return friendlyName }
        if let modelName, !modelName.isEmpty { return modelName }
        return sourceIP
    }
}

struct NATPMPResult: Equatable, Sendable {
    let gateway: String
    let responded: Bool
    let externalIPv4: String?
    let resultCode: Int?
    let error: String?
}

struct PCPResult: Equatable, Sendable {
    let gateway: String
    let responded: Bool
    let epoch: UInt32?
    let resultCode: Int?
    let error: String?
}

struct RouterServicesFinding: Identifiable, Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case upnpFound
        case upnpNotFound
        case externalIP
        case mappings
        case mappingAuth
        case mappingUnavailable
        case natPMPFound
        case natPMPNotFound
        case pcpFound
        case pcpNotFound
    }

    let kind: Kind
    let text: String

    var id: String { "\(kind.rawValue)-\(text)" }
}

struct RouterServicesReport: Equatable, Sendable {
    let generatedAt: Date
    let interfaceNames: [String]
    let gateway: String?
    let igd: UPnPIGDInfo?
    let natPMP: NATPMPResult
    let pcp: PCPResult
    let findings: [RouterServicesFinding]

    var caveat: String {
        String(
            localized:
                "These probes are LAN-side and read-only. They do not prove that the router admin page or UPnP is exposed to the internet, and no port mapping was created or removed."
        )
    }
}

enum NATPMPResponseParser {
    static func parse(_ data: Data, gateway: String) -> NATPMPResult? {
        let bytes = [UInt8](data)
        guard bytes.count >= 12, bytes[0] == 0, bytes[1] == 128 else { return nil }
        let resultCode = Int(bytes[2]) << 8 | Int(bytes[3])
        let external =
            resultCode == 0
            ? "\(bytes[8]).\(bytes[9]).\(bytes[10]).\(bytes[11])" : nil
        return NATPMPResult(
            gateway: gateway, responded: true, externalIPv4: external, resultCode: resultCode,
            error: nil)
    }
}

enum PCPResponseParser {
    static func parse(_ data: Data, gateway: String) -> PCPResult? {
        let bytes = [UInt8](data)
        guard bytes.count >= 24, bytes[0] == 2, bytes[1] & 0x80 != 0, bytes[1] & 0x7F == 0 else {
            return nil
        }
        let resultCode = Int(bytes[3])
        let epoch =
            UInt32(bytes[8]) << 24 | UInt32(bytes[9]) << 16 | UInt32(bytes[10]) << 8
            | UInt32(bytes[11])
        return PCPResult(
            gateway: gateway, responded: true, epoch: resultCode == 0 ? epoch : nil,
            resultCode: resultCode, error: nil)
    }
}

/// Parses the IGD device description. Only the fields shown in the report are
/// kept; the XML comes from the LAN and is parsed without external entities.
final class IGDDescriptionParser: NSObject, XMLParserDelegate {
    private var friendlyName: String?
    private var manufacturer: String?
    private var modelName: String?
    private var modelNumber: String?
    private var udn: String?
    private var services: [(type: String, controlURL: String?)] = []
    private var inService = false
    private var serviceType: String?
    private var controlURL: String?
    private var currentText = ""

    static func parse(_ xml: String, sourceIP: String, location: String) -> UPnPIGDInfo? {
        guard let data = xml.data(using: .utf8) else { return nil }
        let delegate = IGDDescriptionParser()
        let parser = XMLParser(data: data)
        parser.delegate = delegate
        parser.shouldResolveExternalEntities = false
        guard parser.parse() else { return nil }
        let igdService =
            delegate.services.first { service in
                let lower = service.type.lowercased()
                return lower.contains("wanipconnection") || lower.contains("wanpppconnection")
            } ?? delegate.services.first
        var resolvedControl: String?
        if let control = igdService?.controlURL, let base = URL(string: location),
            let url = URL(string: control, relativeTo: base)?.absoluteURL
        {
            resolvedControl = url.absoluteString
        }
        return UPnPIGDInfo(
            sourceIP: sourceIP,
            location: location,
            friendlyName: delegate.friendlyName,
            manufacturer: delegate.manufacturer,
            modelName: delegate.modelName,
            modelNumber: delegate.modelNumber,
            udn: delegate.udn,
            serviceType: igdService?.type,
            controlURL: resolvedControl,
            externalIPAddress: nil,
            portMappings: [],
            mappingErrorCode: nil,
            mappingErrorText: nil,
            mappingEnumerationComplete: false
        )
    }

    func parser(
        _ parser: XMLParser, didStartElement elementName: String, namespaceURI: String?,
        qualifiedName qName: String?, attributes attributeDict: [String: String] = [:]
    ) {
        currentText = ""
        if elementName.lowercased() == "service" {
            inService = true
            serviceType = nil
            controlURL = nil
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        currentText += string
    }

    func parser(
        _ parser: XMLParser, didEndElement elementName: String, namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let name = elementName.lowercased()
        let value = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
        switch name {
        case "friendlyname": if friendlyName == nil { friendlyName = value }
        case "manufacturer": if manufacturer == nil { manufacturer = value }
        case "modelname": if modelName == nil { modelName = value }
        case "modelnumber": if modelNumber == nil { modelNumber = value }
        case "udn": if udn == nil { udn = value }
        case "servicetype": if inService { serviceType = value }
        case "controlurl": if inService { controlURL = value }
        case "service":
            if inService, let serviceType, !serviceType.isEmpty {
                services.append((serviceType, controlURL))
            }
            inService = false
        default:
            break
        }
        currentText = ""
    }
}

enum IGDSoapParser {
    static func externalIPAddress(in xml: String) -> String? {
        guard let value = element("NewExternalIPAddress", in: xml), !value.isEmpty else {
            return nil
        }
        return value
    }

    static func error(in xml: String) -> (code: Int, text: String?)? {
        guard let raw = element("errorCode", in: xml), let code = Int(raw) else { return nil }
        return (code, element("errorDescription", in: xml))
    }

    static func portMapping(in xml: String) -> UPnPPortMapping? {
        guard
            element("NewExternalPort", in: xml) != nil
                || element("NewInternalClient", in: xml) != nil
        else { return nil }
        return UPnPPortMapping(
            remoteHost: element("NewRemoteHost", in: xml),
            externalPort: element("NewExternalPort", in: xml).flatMap(Int.init),
            protocolName: element("NewProtocol", in: xml),
            internalPort: element("NewInternalPort", in: xml).flatMap(Int.init),
            internalClient: element("NewInternalClient", in: xml),
            enabled: element("NewEnabled", in: xml).map { $0 == "1" || $0.lowercased() == "true" },
            description: element("NewPortMappingDescription", in: xml),
            leaseDuration: element("NewLeaseDuration", in: xml).flatMap(Int.init)
        )
    }

    private static func element(_ tag: String, in xml: String) -> String? {
        guard
            let open = xml.range(of: "<\(tag)>", options: .caseInsensitive)
                ?? xml.range(of: "<\(tag) ", options: .caseInsensitive),
            let close = xml.range(
                of: "</\(tag)>", options: .caseInsensitive, range: open.upperBound..<xml.endIndex)
        else { return nil }
        let raw = xml[open.upperBound..<close.lowerBound]
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return raw.isEmpty ? nil : decode(raw)
    }

    private static func decode(_ text: String) -> String {
        text
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&apos;", with: "'")
    }
}

/// Only fetches a UPnP description from a LAN address. A LOCATION header is
/// untrusted input and must not send the app to a WAN host.
enum RouterLocationPolicy {
    static func isLocal(url: URL, sourceIP: String) -> Bool {
        guard let host = url.host?.lowercased(), !host.isEmpty else { return false }
        if host == sourceIP.lowercased() { return true }
        if host.hasSuffix(".local") || !host.contains(".") { return true }
        let parts = host.split(separator: ".").compactMap { Int($0) }
        guard parts.count == 4 else { return false }
        if parts[0] == 10 || parts[0] == 127 { return true }
        if parts[0] == 192 && parts[1] == 168 { return true }
        if parts[0] == 172 && (16...31).contains(parts[1]) { return true }
        if parts[0] == 169 && parts[1] == 254 { return true }
        return false
    }
}

enum RouterServicesAnalyzer {
    static func report(
        interfaceNames: [String],
        gateway: String?,
        igd: UPnPIGDInfo?,
        natPMP: NATPMPResult,
        pcp: PCPResult,
        at now: Date = Date()
    ) -> RouterServicesReport {
        var findings: [RouterServicesFinding] = []

        if let igd {
            findings.append(
                RouterServicesFinding(
                    kind: .upnpFound,
                    text: String(
                        format: String(
                            localized:
                                "A UPnP Internet Gateway Device responded on this LAN: %@ (%@)."
                        ), igd.displayName, igd.sourceIP)))
            if let external = igd.externalIPAddress, !external.isEmpty {
                findings.append(
                    RouterServicesFinding(
                        kind: .externalIP,
                        text: String(
                            format: String(
                                localized: "The router reports its WAN address as %@."),
                            external)))
            }
            if let code = igd.mappingErrorCode {
                if code == 606 || code == 401 {
                    findings.append(
                        RouterServicesFinding(
                            kind: .mappingAuth,
                            text: String(
                                format: String(
                                    localized:
                                        "Port mapping enumeration requires authorization (UPnP error %lld). This does not mean there are no mappings."
                                ), code)))
                } else {
                    findings.append(
                        RouterServicesFinding(
                            kind: .mappingUnavailable,
                            text: String(
                                format: String(
                                    localized:
                                        "Port mapping enumeration failed (UPnP error %lld). The mapping count is unknown."
                                ), code)))
                }
            } else if igd.mappingEnumerationComplete {
                findings.append(
                    RouterServicesFinding(
                        kind: .mappings,
                        text: String(
                            format: String(
                                localized:
                                    "The router returned %lld port mapping entries to this read-only query."
                            ), igd.portMappings.count)))
            } else if !igd.portMappings.isEmpty {
                findings.append(
                    RouterServicesFinding(
                        kind: .mappings,
                        text: String(
                            format: String(
                                localized:
                                    "The router returned at least %lld port mapping entries to this read-only query; the list may be incomplete."
                            ), igd.portMappings.count)))
            } else {
                findings.append(
                    RouterServicesFinding(
                        kind: .mappingUnavailable,
                        text: String(
                            localized:
                                "Port mapping enumeration returned no entries and no error. The mapping count is unknown."
                        )))
            }
        } else {
            let names =
                interfaceNames.isEmpty
                ? String(localized: "the available LAN interfaces")
                : interfaceNames.joined(separator: ", ")
            findings.append(
                RouterServicesFinding(
                    kind: .upnpNotFound,
                    text: String(
                        format: String(
                            localized:
                                "No UPnP IGD response was observed on %@. UPnP may be disabled, blocked by a firewall or Wi-Fi isolation, or not supported; this is not proof that UPnP is off."
                        ), names)))
        }

        if natPMP.responded {
            if let external = natPMP.externalIPv4 {
                findings.append(
                    RouterServicesFinding(
                        kind: .natPMPFound,
                        text: String(
                            format: String(
                                localized:
                                    "A NAT-PMP gateway responded and reported external IPv4 %@."),
                            external)))
            } else {
                findings.append(
                    RouterServicesFinding(
                        kind: .natPMPFound,
                        text: String(
                            format: String(
                                localized:
                                    "A NAT-PMP gateway responded with result code %lld."),
                            natPMP.resultCode ?? -1)))
            }
        } else {
            findings.append(
                RouterServicesFinding(
                    kind: .natPMPNotFound,
                    text: String(
                        format: String(
                            localized:
                                "No NAT-PMP response was observed from %@. It may be disabled, blocked or not supported."
                        ), gateway ?? String(localized: "the gateway"))))
        }

        if pcp.responded {
            if let code = pcp.resultCode, code != 0 {
                findings.append(
                    RouterServicesFinding(
                        kind: .pcpFound,
                        text: String(
                            format: String(
                                localized: "A PCP server responded with result code %lld; no mapping was created."
                            ), code)))
            } else {
                findings.append(
                    RouterServicesFinding(
                        kind: .pcpFound,
                        text: String(
                            localized:
                                "A PCP server responded; no mapping was created.")))
            }
        } else {
            findings.append(
                RouterServicesFinding(
                    kind: .pcpNotFound,
                    text: String(
                        format: String(
                            localized:
                                "No PCP response was observed from %@. It may be disabled, blocked or not supported."
                        ), gateway ?? String(localized: "the gateway"))))
        }

        return RouterServicesReport(
            generatedAt: now, interfaceNames: interfaceNames, gateway: gateway, igd: igd,
            natPMP: natPMP, pcp: pcp, findings: findings)
    }
}
