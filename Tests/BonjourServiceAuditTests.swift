import XCTest

final class BonjourServiceAuditTests: XCTestCase {
    private func service(
        _ name: String, _ type: String, interfaces: [String] = ["en0"],
        txt: [String: String] = [:]
    ) -> BonjourServiceObservation {
        BonjourServiceObservation(
            name: name, type: type, domain: "local.", interfaces: interfaces, txt: txt)
    }

    func testCatalogStaysWithinDeclaredBonjourTypes() {
        XCTAssertTrue(BonjourServiceCatalog.types.contains("_ssh._tcp"))
        XCTAssertTrue(BonjourServiceCatalog.types.contains("_ipp._tcp"))
        XCTAssertTrue(BonjourServiceCatalog.types.contains("_airplay._tcp"))
        XCTAssertFalse(BonjourServiceCatalog.types.contains("_services._dns-sd._udp"))
    }

    func testEmptyBrowseIsNotACleanNetworkVerdict() {
        let report = BonjourServiceAuditAnalyzer.report(services: [], duration: 2.5)
        XCTAssertEqual(report.findings.map(\.kind), [.empty])
        XCTAssertTrue(report.findings[0].text.contains("not a clean-network verdict"))
    }

    func testPolicyDeniedIsActionableAndEmpty() {
        let report = BonjourServiceAuditAnalyzer.report(
            services: [service("Mac", "_ssh._tcp")], duration: 2.5, status: .policyDenied)
        XCTAssertEqual(report.findings.map(\.kind), [.permissionDenied])
        XCTAssertTrue(report.services.isEmpty)
        XCTAssertTrue(report.findings[0].text.contains("Local Network"))
    }

    func testServiceCategoriesAreObservationsNotSecurityVerdicts() {
        let report = BonjourServiceAuditAnalyzer.report(
            services: [
                service("NAS", "_smb._tcp"),
                service("Brother", "_ipp._tcp"),
                service("Living Room", "_airplay._tcp"),
                service("MacBook", "_ssh._tcp"),
                service("Router", "_http._tcp", txt: ["model": "EX-1"]),
            ],
            duration: 2.5)
        let kinds = report.findings.map(\.kind)
        XCTAssertTrue(kinds.contains(.observed))
        XCTAssertTrue(kinds.contains(.fileSharing))
        XCTAssertTrue(kinds.contains(.printing))
        XCTAssertTrue(kinds.contains(.media))
        XCTAssertTrue(kinds.contains(.remoteAccess))
        XCTAssertTrue(kinds.contains(.webInterface))
        let remote = report.findings.first { $0.kind == .remoteAccess }?.text ?? ""
        XCTAssertTrue(remote.contains("does not imply reachability"))
        XCTAssertFalse(remote.lowercased().contains("insecure"))
        let web = report.findings.first { $0.kind == .webInterface }?.text ?? ""
        XCTAssertTrue(web.contains("does not prove"))
    }

    func testTxtPreviewIsBoundedAndDeterministic() {
        var txt: [String: String] = [:]
        for index in 0..<10 { txt["key\(index)"] = "value\(index)" }
        let item = service("Device", "_http._tcp", txt: txt)
        let preview = item.txtPreview
        XCTAssertTrue(preview.contains("key0=value0"))
        XCTAssertFalse(preview.contains("key9=value9"))
        XCTAssertEqual(preview, item.txtPreview)
    }
}
