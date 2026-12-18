import XCTest

final class IPv6RealityCheckTests: XCTestCase {
    private func address(_ value: String, flags: UInt32 = 0) -> IPv6AddressState {
        IPv6AddressState(address: value, prefixLength: 64, flags: flags)
    }

    private func snapshot(
        _ interface: String = "en0", addresses: [IPv6AddressState], router: String? = nil
    ) -> IPv6InterfaceSnapshot {
        IPv6InterfaceSnapshot(interface: interface, addresses: addresses, publishedRouter: router)
    }

    func testGlobalAddressWithoutAnyDefaultRouteIsMissingRoute() {
        let report = IPv6RealityCheck.report(
            interfaces: [snapshot(addresses: [address("2001:db8::10")])],
            defaultRoutes: [],
            dnsServers: [])

        XCTAssertTrue(report.findings.map(\.kind).contains(.missingDefaultRoute))
        XCTAssertTrue(report.findings.first?.text.contains("local IPv6") == true)
    }

    func testDefaultOnAnotherInterfaceIsInformationNotAFault() {
        let report = IPv6RealityCheck.report(
            interfaces: [snapshot(addresses: [address("2001:db8::10")])],
            defaultRoutes: [IPv6DefaultRoute(gateway: "fe80::1%utun4", interface: "utun4")],
            dnsServers: [])

        let kinds = report.findings.map(\.kind)
        XCTAssertFalse(kinds.contains(.missingDefaultRoute))
        XCTAssertTrue(kinds.contains(.defaultOnOtherInterface))
    }

    func testPublishedRouterMissingFromRouteTableIsInconsistency() {
        let report = IPv6RealityCheck.report(
            interfaces: [
                snapshot(addresses: [address("2001:db8::10")], router: "fe80::1")
            ],
            defaultRoutes: [],
            dnsServers: [])

        XCTAssertTrue(report.findings.map(\.kind).contains(.routerNotInRoutes))
        XCTAssertTrue(report.findings.first { $0.kind == .routerNotInRoutes }?.text.contains("fe80::1") == true)
    }

    func testTwoPrefixesWithOneDefaultIsInformation() {
        let report = IPv6RealityCheck.report(
            interfaces: [
                snapshot(addresses: [
                    address("2001:db8:1::10"), address("2001:db8:2::10"),
                ])
            ],
            defaultRoutes: [IPv6DefaultRoute(gateway: "fe80::1%en0", interface: "en0")],
            dnsServers: [])

        let finding = report.findings.first { $0.kind == .multiplePrefixes }
        XCTAssertNotNil(finding)
        XCTAssertTrue(finding?.text.contains("2") == true)
    }

    func testStableAndTemporaryAddressInOnePrefixAreNotTwoPrefixes() {
        let report = IPv6RealityCheck.report(
            interfaces: [
                snapshot(addresses: [
                    address("2001:db8:1::10"),
                    address("2001:db8:1::99", flags: IPv6AddressState.temporaryFlag),
                ])
            ],
            defaultRoutes: [IPv6DefaultRoute(gateway: "fe80::1%en0", interface: "en0")],
            dnsServers: [])

        XCTAssertFalse(report.findings.map(\.kind).contains(.multiplePrefixes))
        XCTAssertTrue(report.findings.map(\.kind).contains(.addressModes))
    }

    func testAllGlobalAddressesDeprecatedIsNamed() {
        let report = IPv6RealityCheck.report(
            interfaces: [
                snapshot(addresses: [
                    address("2001:db8:1::10", flags: IPv6AddressState.deprecatedFlag)
                ])
            ],
            defaultRoutes: [IPv6DefaultRoute(gateway: "fe80::1%en0", interface: "en0")],
            dnsServers: [])

        XCTAssertTrue(report.findings.map(\.kind).contains(.deprecatedOnly))
    }

    func testUnavailableRouteTableDoesNotClaimAMissingRoute() {
        let report = IPv6RealityCheck.report(
            interfaces: [snapshot(addresses: [address("2001:db8::10")])],
            defaultRoutes: [],
            dnsServers: [],
            routeTableReadable: false)

        XCTAssertFalse(report.findings.map(\.kind).contains(.missingDefaultRoute))
        XCTAssertTrue(report.findings.map(\.kind).contains(.unavailable))
    }

    func testLinkLocalDNSIsNamedAsPossibleRDNSSWithoutProof() {
        let report = IPv6RealityCheck.report(
            interfaces: [snapshot(addresses: [address("fe80::10")])],
            defaultRoutes: [],
            dnsServers: ["fe80::1"])

        let finding = report.findings.first { $0.kind == .linkLocalDNS }
        XCTAssertTrue(finding?.text.contains("not proven") == true)
    }

    func testNoGlobalAddressIsNormalNotAFault() {
        let report = IPv6RealityCheck.report(
            interfaces: [snapshot(addresses: [address("fe80::10")])],
            defaultRoutes: [],
            dnsServers: [])

        XCTAssertEqual(report.findings.map(\.kind), [.noGlobalIPv6])
    }

    func testMCPPayloadIncludesRoutesAndAddressFlags() {
        let report = IPv6RealityCheck.report(
            interfaces: [
                snapshot(
                    addresses: [
                        address("2001:db8::10", flags: IPv6AddressState.temporaryFlag)
                    ], router: "fe80::1")
            ],
            defaultRoutes: [IPv6DefaultRoute(gateway: "fe80::1%en0", interface: "en0")],
            dnsServers: ["fe80::1"])
        let payload = MCPToolkit.ipv6RealityPayload(report)
        XCTAssertEqual(payload["routeTableReadable"] as? Bool, true)
        let routes = payload["defaultRoutes"] as? [[String: Any]]
        XCTAssertEqual(routes?.first?["interface"] as? String, "en0")
        let interfaces = payload["interfaces"] as? [[String: Any]]
        let addresses = interfaces?.first?["addresses"] as? [[String: Any]]
        XCTAssertEqual(addresses?.first?["temporary"] as? Bool, true)
        XCTAssertEqual(addresses?.first?["global"] as? Bool, true)
        let findings = payload["findings"] as? [[String: Any]]
        XCTAssertTrue(
            findings?.contains { $0["kind"] as? String == "linkLocalDNS" } == true)
    }

    func testFlagsClassifySLAACDHCPv6AndTemporary() {
        let flags = IPv6AddressState.autoconfFlag | IPv6AddressState.temporaryFlag
        let item = address("2001:db8::10", flags: flags)
        XCTAssertTrue(item.isSLAAC)
        XCTAssertTrue(item.isTemporary)
        XCTAssertFalse(item.isDHCPv6)
        XCTAssertTrue(item.isGlobal)
    }
}
