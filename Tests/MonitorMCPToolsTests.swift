import Foundation
import XCTest
import LanFiCore

final class MonitorMCPToolsTests: XCTestCase {
    func testProxyPayloadCarriesConfigurationAndFindings() throws {
        let settings = ProxySettings(
            http: ProxyEndpoint(host: "proxy.local", port: 8080), https: nil, socks: nil,
            pacEnabled: false, pacURL: nil, pacInline: false, autoDiscovery: false,
            exceptions: ["*.local"], excludeSimpleHostnames: false, fallbackAllowed: true)
        let report = ProxyAuditAnalyzer.report(settings: settings)
        let payload = MCPToolkit.proxyAuditPayload(report)
        let encoded = try XCTUnwrap(payload["settings"] as? [String: Any])
        let http = try XCTUnwrap(encoded["http"] as? [String: Any])
        XCTAssertEqual(http["host"] as? String, "proxy.local")
        XCTAssertEqual(http["port"] as? Int, 8080)
        XCTAssertEqual(encoded["fallbackAllowed"] as? Bool, true)
        XCTAssertNotNil(payload["generatedAt"] as? String)
        XCTAssertFalse((payload["findings"] as? [[String: Any]] ?? []).isEmpty)
    }

    func testRouterPayloadIsReadOnlyAndKeepsUnknownsAsNull() throws {
        let nat = NATPMPResult(gateway: "192.168.1.1", responded: false, externalIPv4: nil, resultCode: nil, error: nil)
        let pcp = PCPResult(gateway: "192.168.1.1", responded: false, epoch: nil, resultCode: nil, error: nil)
        let report = RouterServicesAnalyzer.report(
            interfaceNames: ["en0"], gateway: "192.168.1.1", igd: nil, natPMP: nat, pcp: pcp)
        let payload = MCPToolkit.routerServicesPayload(report)
        XCTAssertTrue(payload["upnpIGD"] is NSNull)
        let natPayload = try XCTUnwrap(payload["natPMP"] as? [String: Any])
        XCTAssertTrue(natPayload["externalIPv4"] is NSNull)
        XCTAssertEqual(natPayload["responded"] as? Bool, false)
        XCTAssertTrue((payload["caveat"] as? String ?? "").contains("read-only"))
    }

    func testBonjourPayloadRedactsTXTAndLabelsDenial() throws {
        let service = BonjourServiceObservation(
            name: "Printer", type: "_ipp._tcp", domain: "local.", interfaces: ["en0"],
            txt: ["model": "X1", "auth_token": "secret-value", "note": String(repeating: "a", count: 300)])
        let report = BonjourServiceAuditAnalyzer.report(services: [service], duration: 2.5)
        let payload = MCPToolkit.bonjourServicesPayload(report)
        XCTAssertEqual(payload["status"] as? String, "observed")
        let services = try XCTUnwrap(payload["services"] as? [[String: Any]])
        let txt = try XCTUnwrap(services.first?["txt"] as? [String: String])
        XCTAssertEqual(txt["auth_token"], "<redacted>")
        XCTAssertEqual(txt["model"], "X1")
        XCTAssertEqual(txt["note"]?.count, 256)

        let denied = BonjourServiceAuditAnalyzer.report(
            services: [], duration: 2.5, status: .policyDenied)
        XCTAssertEqual(MCPToolkit.bonjourServicesPayload(denied)["status"] as? String, "permission_denied")
        let empty = BonjourServiceAuditAnalyzer.report(services: [], duration: 2.5)
        XCTAssertEqual(MCPToolkit.bonjourServicesPayload(empty)["status"] as? String, "empty_window")
    }

    func testTCPIPStackPayloadReportsTCPAsNotMeasured() throws {
        let ip: [String: UInt64] = ["total packets received": 10]
        let old = TCPIPStackSnapshot(
            capturedAt: Date(timeIntervalSince1970: 0), ip: ip, ip6: [:], udp: [:], icmp6: [:],
            interface: nil, mbuf: nil)
        let new = TCPIPStackSnapshot(
            capturedAt: Date(timeIntervalSince1970: 5), ip: ["total packets received": 25], ip6: [:],
            udp: [:], icmp6: [:], interface: nil, mbuf: nil)
        let report = TCPIPStackAuditAnalyzer.report(baseline: old, current: new)
        let payload = MCPToolkit.tcpipStackPayload(report)
        let measured = try XCTUnwrap(payload["measured"] as? [String: Bool])
        XCTAssertEqual(measured["ipv4"], true)
        XCTAssertEqual(measured["udp"], false)
        XCTAssertEqual(measured["tcp"], false)
        let delta = try XCTUnwrap(payload["delta"] as? [String: Any])
        XCTAssertEqual((delta["ipReceived"] as? NSNumber)?.uint64Value, 15)
        XCTAssertEqual(payload["durationSeconds"] as? Double, 5)
    }
}
