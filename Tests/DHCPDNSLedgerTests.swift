import XCTest

final class DHCPDNSLedgerTests: XCTestCase {
    private func lease(
        id: String = "svc-1", name: String = "Wi-Fi", offered: [String] = ["192.168.1.1"],
        state: [String] = ["192.168.1.1"], manual: [String] = [], expiry: Date? = nil
    ) -> DHCPLeaseSnapshot {
        DHCPLeaseSnapshot(
            serviceID: id, serviceName: name, interfaceName: "en0", isPrimaryIPv4: true,
            leaseStart: Date(timeIntervalSince1970: 100), leaseExpiry: expiry, leaseSeconds: 86_400,
            serverID: "192.168.1.1", offeredDNSServers: offered, offeredDomainName: "lan",
            offeredSearchDomains: [], stateDNSServers: state, manualDNSServers: manual,
            stateSearchDomains: [], supplementalMatchDomains: [], supplementalDNSServers: [])
    }

    private func ledger(
        leases: [DHCPLeaseSnapshot], defaultDNS: [String] = ["192.168.1.1"],
        at now: Date = Date(timeIntervalSince1970: 1000)
    ) -> DHCPDNSLedger {
        DHCPDNSLedger(
            generatedAt: now, primaryServiceID: "svc-1", defaultDNSServers: defaultDNS,
            defaultSearchDomains: [], leases: leases)
    }

    func testOption6DecodesFourByteServersAndRejectsMalformed() {
        let data = Data([192, 168, 1, 1, 1, 1, 1, 1])
        XCTAssertEqual(DHCPOptionDecoder.ipv4List(data), ["192.168.1.1", "1.1.1.1"])
        XCTAssertNil(DHCPOptionDecoder.ipv4List(Data([192, 168, 1])))
        XCTAssertNil(DHCPOptionDecoder.ipv4List(Data()))
        XCTAssertEqual(DHCPOptionDecoder.ipv4(Data([8, 8, 8, 8])), "8.8.8.8")
        XCTAssertNil(DHCPOptionDecoder.ipv4(Data([8, 8, 8])))
    }

    func testOption119DecompressesPointers() {
        // "lan" at offset 0, then "corp" + pointer to offset 0.
        let first = Data([3, 108, 97, 110, 0])
        let second = Data([4, 99, 111, 114, 112, 0xC0, 0x00])
        XCTAssertEqual(
            DHCPOptionDecoder.searchDomains(first + second), ["lan", "corp.lan"])
    }

    func testOption119StopsOnLoopingPointer() {
        let loop = Data([0xC0, 0x00])
        XCTAssertTrue(DHCPOptionDecoder.searchDomains(loop).isEmpty)
    }

    func testSecondsAndStringOptions() {
        XCTAssertEqual(DHCPOptionDecoder.seconds(Data([0, 0, 0x01, 0x00])), 256)
        XCTAssertNil(DHCPOptionDecoder.seconds(Data([1, 2])))
        XCTAssertEqual(
            DHCPOptionDecoder.string(Data([108, 97, 110, 0, 120])), "lan")
    }

    func testMatchingDNSIsReportedAsMatch() {
        let findings = DHCPDNSLedgerAnalyzer.findings(for: ledger(leases: [lease()]))
        XCTAssertEqual(findings.map(\.kind), [.dnsMatches])
    }

    func testActiveResolverThatDiffersIsExplainedNotCalledAFault() {
        let findings = DHCPDNSLedgerAnalyzer.findings(
            for: ledger(
                leases: [lease(offered: ["192.168.1.1"], state: ["1.1.1.1"], manual: ["1.1.1.1"])]))
        XCTAssertTrue(findings.map(\.kind).contains(.manualOverride))
        let text = findings.first { $0.kind == .manualOverride }?.text ?? ""
        XCTAssertTrue(text.contains("1.1.1.1"))
        XCTAssertFalse(text.lowercased().contains("hijack"))
    }

    func testNoManualOverrideButDifferentStateIsReportedWithReasons() {
        let findings = DHCPDNSLedgerAnalyzer.findings(
            for: ledger(leases: [lease(offered: ["192.168.1.1"], state: ["1.1.1.1"])]))
        let finding = findings.first { $0.kind == .offeredNotUsed }
        XCTAssertTrue(finding?.text.contains("VPN") == true)
    }

    func testExpiringLeaseIsWarned() {
        let now = Date(timeIntervalSince1970: 1000)
        let findings = DHCPDNSLedgerAnalyzer.findings(
            for: ledger(
                leases: [lease(expiry: Date(timeIntervalSince1970: 1300))], at: now))
        XCTAssertTrue(findings.map(\.kind).contains(.expiringLease))
    }

    func testNoLeaseIsNotADHCPFailure() {
        let findings = DHCPDNSLedgerAnalyzer.findings(for: ledger(leases: []))
        XCTAssertEqual(findings.map(\.kind), [.noLease])
        XCTAssertTrue(findings.first?.text.contains("static") == true)
    }

    func testMCPPayloadNamesLeaseFieldsAndFindings() {
        let payload = MCPToolkit.dhcpDNSPayload(
            ledger(
                leases: [
                    lease(offered: ["192.168.1.1"], state: ["1.1.1.1"], manual: ["1.1.1.1"])
                ]))
        XCTAssertEqual(payload["defaultDNSServers"] as? [String], ["192.168.1.1"])
        let leases = payload["leases"] as? [[String: Any]]
        XCTAssertEqual(leases?.first?["serviceID"] as? String, "svc-1")
        XCTAssertEqual(leases?.first?["primaryIPv4"] as? Bool, true)
        XCTAssertEqual(leases?.first?["manualDNSServers"] as? [String], ["1.1.1.1"])
        let findings = payload["findings"] as? [[String: Any]]
        XCTAssertTrue(
            findings?.contains { $0["kind"] as? String == "manualOverride" } == true)
    }

    func testIPv6DefaultDNSIsNamedAsPossibleRDNSSOrDHCPv6() {
        let findings = DHCPDNSLedgerAnalyzer.findings(
            for: ledger(leases: [lease()], defaultDNS: ["fe80::1", "192.168.1.1"]))
        XCTAssertTrue(findings.map(\.kind).contains(.ipv6DNS))
        XCTAssertTrue(
            findings.first { $0.kind == .ipv6DNS }?.text.contains("Router Advertisements") == true)
    }
}
