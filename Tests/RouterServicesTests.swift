import XCTest

final class RouterServicesTests: XCTestCase {
    func testNATPMPResponseParsesExternalAddress() {
        let data = Data([0, 128, 0, 0, 0, 0, 0, 10, 203, 0, 113, 7])
        let result = NATPMPResponseParser.parse(data, gateway: "192.168.1.1")
        XCTAssertEqual(result?.responded, true)
        XCTAssertEqual(result?.externalIPv4, "203.0.113.7")
        XCTAssertEqual(result?.resultCode, 0)
    }

    func testNATPMPErrorCodeIsNotAnAddress() {
        let data = Data([0, 128, 0, 2, 0, 0, 0, 10, 0, 0, 0, 0])
        let result = NATPMPResponseParser.parse(data, gateway: "192.168.1.1")
        XCTAssertEqual(result?.responded, true)
        XCTAssertNil(result?.externalIPv4)
        XCTAssertEqual(result?.resultCode, 2)
    }

    func testPCPAnnounceParsesEpoch() {
        var bytes = [UInt8](repeating: 0, count: 24)
        bytes[0] = 2
        bytes[1] = 0x80
        bytes[8] = 0
        bytes[9] = 0
        bytes[10] = 1
        bytes[11] = 2
        let result = PCPResponseParser.parse(Data(bytes), gateway: "192.168.1.1")
        XCTAssertEqual(result?.responded, true)
        XCTAssertEqual(result?.epoch, 258)
        XCTAssertEqual(result?.resultCode, 0)
    }

    func testIGDDescriptionParsesNameAndControlURL() {
        let xml = """
            <?xml version="1.0"?>
            <root xmlns="urn:schemas-upnp-org:device-1-0">
              <device>
                <deviceType>urn:schemas-upnp-org:device:InternetGatewayDevice:1</deviceType>
                <friendlyName>Home Router</friendlyName>
                <manufacturer>Example</manufacturer>
                <modelName>EX-1</modelName>
                <UDN>uuid:abc</UDN>
                <serviceList>
                  <service>
                    <serviceType>urn:schemas-upnp-org:service:WANIPConnection:1</serviceType>
                    <controlURL>/ctl/IPConn</controlURL>
                  </service>
                </serviceList>
              </device>
            </root>
            """
        let info = IGDDescriptionParser.parse(
            xml, sourceIP: "192.168.1.1", location: "http://192.168.1.1:5000/rootDesc.xml")
        XCTAssertEqual(info?.friendlyName, "Home Router")
        XCTAssertEqual(info?.modelName, "EX-1")
        XCTAssertEqual(info?.serviceType, "urn:schemas-upnp-org:service:WANIPConnection:1")
        XCTAssertEqual(info?.controlURL, "http://192.168.1.1:5000/ctl/IPConn")
    }

    func testSoapParserReadsExternalIPErrorAndMapping() {
        let external = "<NewExternalIPAddress>198.51.100.4</NewExternalIPAddress>"
        XCTAssertEqual(IGDSoapParser.externalIPAddress(in: external), "198.51.100.4")

        let error = "<errorCode>606</errorCode><errorDescription>Action not authorized</errorDescription>"
        XCTAssertEqual(IGDSoapParser.error(in: error)?.code, 606)
        XCTAssertEqual(IGDSoapParser.error(in: error)?.text, "Action not authorized")

        let mapping = """
            <NewRemoteHost></NewRemoteHost><NewExternalPort>443</NewExternalPort>
            <NewProtocol>TCP</NewProtocol><NewInternalPort>8443</NewInternalPort>
            <NewInternalClient>192.168.1.20</NewInternalClient><NewEnabled>1</NewEnabled>
            <NewPortMappingDescription>web</NewPortMappingDescription>
            <NewLeaseDuration>0</NewLeaseDuration>
            """
        let parsed = IGDSoapParser.portMapping(in: mapping)
        XCTAssertEqual(parsed?.externalPort, 443)
        XCTAssertEqual(parsed?.protocolName, "TCP")
        XCTAssertEqual(parsed?.internalClient, "192.168.1.20")
        XCTAssertEqual(parsed?.enabled, true)
    }

    func testLocationPolicyRejectsWANHost() {
        XCTAssertTrue(
            RouterLocationPolicy.isLocal(
                url: URL(string: "http://192.168.1.1:5000/rootDesc.xml")!,
                sourceIP: "192.168.1.1"))
        XCTAssertFalse(
            RouterLocationPolicy.isLocal(
                url: URL(string: "http://203.0.113.5/rootDesc.xml")!,
                sourceIP: "192.168.1.1"))
    }

    func testNoUPnPResponseIsNotProofThatUPnPIsOff() {
        let report = RouterServicesAnalyzer.report(
            interfaceNames: ["en0"], gateway: "192.168.1.1", igd: nil,
            natPMP: NATPMPResult(
                gateway: "192.168.1.1", responded: false, externalIPv4: nil, resultCode: nil,
                error: nil),
            pcp: PCPResult(gateway: "192.168.1.1", responded: false, epoch: nil, resultCode: nil, error: nil))
        let upnp = report.findings.first { $0.kind == .upnpNotFound }?.text ?? ""
        XCTAssertTrue(upnp.contains("not proof"))
        XCTAssertTrue(upnp.contains("en0"))
        XCTAssertTrue(report.caveat.contains("LAN-side"))
        XCTAssertTrue(report.caveat.contains("no port mapping"))
    }

    func testMappingAuthErrorIsNotZeroMappings() {
        let igd = UPnPIGDInfo(
            sourceIP: "192.168.1.1", location: "http://192.168.1.1/rootDesc.xml",
            friendlyName: "Home Router", manufacturer: nil, modelName: nil, modelNumber: nil,
            udn: nil, serviceType: nil, controlURL: nil, externalIPAddress: "198.51.100.4",
            portMappings: [], mappingErrorCode: 606, mappingErrorText: "Action not authorized",
            mappingEnumerationComplete: false)
        let report = RouterServicesAnalyzer.report(
            interfaceNames: ["en0"], gateway: "192.168.1.1", igd: igd,
            natPMP: NATPMPResult(
                gateway: "192.168.1.1", responded: true, externalIPv4: "198.51.100.4",
                resultCode: 0, error: nil),
            pcp: PCPResult(gateway: "192.168.1.1", responded: true, epoch: 7, resultCode: 0, error: nil))
        let kinds = report.findings.map(\.kind)
        XCTAssertTrue(kinds.contains(.upnpFound))
        XCTAssertTrue(kinds.contains(.externalIP))
        XCTAssertTrue(kinds.contains(.mappingAuth))
        XCTAssertTrue(kinds.contains(.natPMPFound))
        XCTAssertTrue(kinds.contains(.pcpFound))
        XCTAssertFalse(kinds.contains(.mappings))
        XCTAssertTrue(
            report.findings.first { $0.kind == .mappingAuth }?.text.contains("does not mean there are no mappings")
                == true)
    }
}
