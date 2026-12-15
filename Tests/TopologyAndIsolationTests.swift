import XCTest
import LanFiCore

final class GuestIsolationAuditTests: XCTestCase {
    private func device(
        _ ip: String, gateway: Bool = false, mine: Bool = false, ports: [UInt16] = [],
        services: [String] = []
    ) -> LANDevice {
        LANDevice(
            ip: ip, mac: "AA:BB:CC:DD:EE:FF", vendor: "Test", hostname: nil,
            openPorts: ports, latencyMilliseconds: 2, isGateway: gateway, isThisMac: mine,
            isNew: false, services: services)
    }

    private func scan(_ devices: [LANDevice], denied: Bool = false) -> LANScanResult {
        LANScanResult(
            interfaceName: "en0", subnet: "192.168.1.0/24", gateway: "192.168.1.1",
            devices: devices, scannedAt: Date(timeIntervalSince1970: 0),
            localNetworkAccessLikelyDenied: denied)
    }

    func testOtherClientsAnsweringMeansIsolationIsOff() {
        let report = GuestIsolationAudit.evaluate(
            scan: scan([
                device("192.168.1.1", gateway: true),
                device("192.168.1.20", mine: true),
                device("192.168.1.30", ports: [22], services: ["ssh"]),
            ]))
        XCTAssertEqual(report.verdict, .reachable)
        XCTAssertEqual(report.peerCount, 1)
        XCTAssertEqual(report.multicastPeerCount, 1)
        XCTAssertEqual(report.openPortPeers.first?.ports, [22])
    }

    func testGatewayAloneLooksIsolatedButSaysSo() {
        let report = GuestIsolationAudit.evaluate(
            scan: scan([
                device("192.168.1.1", gateway: true),
                device("192.168.1.20", mine: true),
            ]))
        XCTAssertEqual(report.verdict, .isolated)
        XCTAssertEqual(report.peerCount, 0)
    }

    func testDeniedLocalNetworkAccessIsUnknown() {
        let report = GuestIsolationAudit.evaluate(
            scan: scan([device("192.168.1.1", gateway: true)], denied: true))
        XCTAssertEqual(report.verdict, .unknown)
    }
}
