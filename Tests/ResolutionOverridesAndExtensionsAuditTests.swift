import XCTest

final class ResolutionOverridesAndExtensionsAuditTests: XCTestCase {
    func testHostsParserSkipsCommentsAndFlagsLocalAndAppleNames() {
        let text = """
            ##
            # comment
            127.0.0.1 localhost
            0.0.0.0 adobe.io adobe.example.com # trailing comment
            0.0.0.0 ocsp.apple.com
            127.0.0.1 printer.local
            not-an-address example.com
            """
        let entries = HostsParser.parse(text)
        XCTAssertEqual(entries.count, 4)
        XCTAssertEqual(entries.first { $0.names.contains("localhost") }?.lineNumber, 3)
        XCTAssertEqual(entries.first { $0.names.contains("adobe.io") }?.names.count, 2)
        XCTAssertTrue(entries.first { $0.names.contains("ocsp.apple.com") }?.hasAppleName == true)
        XCTAssertTrue(entries.first { $0.names.contains("printer.local") }?.hasLocalName == true)
    }

    func testResolverFileAndSearchDomainParsers() {
        let resolver = ResolverFileParser.parse(
            domain: "corp.example",
            text: """
                # comment
                nameserver 10.0.0.53
                nameserver 10.0.0.54
                search corp.example example.net
                port 5353
                """)
        XCTAssertEqual(resolver.domain, "corp.example")
        XCTAssertEqual(resolver.nameservers, ["10.0.0.53", "10.0.0.54"])
        XCTAssertEqual(resolver.searchDomains, ["corp.example", "example.net"])
        XCTAssertEqual(resolver.port, 5353)

        let scutil = """
            resolver #1
              search domain[0] : lan
              search domain[1] : home.arpa
              nameserver[0] : 192.168.1.1
            resolver #2
              search domain[0] : lan
              domain   : local
              options  : mdns
            """
        XCTAssertEqual(SearchDomainParser.parse(scutil), ["lan", "home.arpa"])
    }

    func testResolutionAnalyzerReportsAppleLocalAndResolverOverrides() {
        let apple = HostsEntry(
            id: "a", address: "0.0.0.0", names: ["ocsp.apple.com", "gs.apple.com"], lineNumber: 1)
        let local = HostsEntry(
            id: "b", address: "127.0.0.1", names: ["printer.local"], lineNumber: 2)
        let resolver = ResolverFile(
            id: "corp.example", domain: "corp.example", nameservers: ["10.0.0.53"],
            searchDomains: [], port: nil)
        let report = ResolutionOverridesAnalyzer.report(
            hostsEntries: [apple, local], hostsReadable: true, resolverFiles: [resolver],
            searchDomains: ["local"])
        XCTAssertTrue(report.findings.contains { $0.kind == .hostsAppleNames })
        XCTAssertTrue(report.findings.contains { $0.kind == .hostsLocalNames })
        XCTAssertTrue(report.findings.contains { $0.kind == .resolverFile })
        XCTAssertTrue(report.findings.contains { $0.kind == .searchDomainLocal })
        XCTAssertFalse(report.findings.contains { $0.kind == .noOverrides })

        let appleFinding = report.findings.first { $0.kind == .hostsAppleNames }?.text ?? ""
        XCTAssertTrue(appleFinding.contains("gs.apple.com"))
    }

    func testResolutionAnalyzerHonestWhenHostsOrResolverUnreadable() {
        let unreadableHosts = ResolutionOverridesAnalyzer.report(
            hostsEntries: [], hostsReadable: false, resolverFiles: nil, searchDomains: [])
        XCTAssertTrue(unreadableHosts.findings.contains { $0.kind == .hostsUnreadable })
        XCTAssertTrue(unreadableHosts.findings.contains { $0.kind == .resolverUnreadable })
        XCTAssertFalse(unreadableHosts.findings.contains { $0.kind == .noOverrides })

        let clean = ResolutionOverridesAnalyzer.report(
            hostsEntries: [], hostsReadable: true, resolverFiles: [], searchDomains: ["lan"])
        XCTAssertTrue(clean.findings.contains { $0.kind == .noOverrides })
        XCTAssertFalse(clean.findings.contains { $0.kind == .hostsCustom })
    }

    func testSystemExtensionsParserReadsAllCategories() {
        let text = """
            3 extension(s)
            --- com.apple.system_extension.network_extension (Go to Settings)
            enabled\tactive\tteamID\tbundleID (version)\tname\t[state]
            *\t*\t2XZUN9L63Z\tcom.vendor.vpn.snextension (2.2/19)\tsnextension\t[activated enabled]
            *\t\tABCDE12345\tcom.apple.networkextension (1.0/1)\tApple Net\t[activated enabled]
            --- com.apple.system_extension.endpoint_security
            enabled\tactive\tteamID\tbundleID (version)\tname\t[state]
            *\t*\tVBG97UB4TA\tcom.vendor.agent.extension (4.6.0/4.6.0)\tAgent\t[activated disabled]
            """
        let parsed = SystemExtensionsParser.parse(text)
        XCTAssertEqual(parsed?.count, 3)
        XCTAssertEqual(parsed?.first?.category, .network)
        XCTAssertEqual(parsed?.first?.version, "2.2/19")
        XCTAssertEqual(parsed?.first?.state, .enabled)
        XCTAssertTrue(parsed?.first?.isThirdParty == true)
        XCTAssertTrue(parsed?[1].isApple == true)
        XCTAssertEqual(parsed?.last?.category, .endpointSecurity)
        XCTAssertEqual(parsed?.last?.state, .disabled)
    }

    func testSystemExtensionsParserReturnsNilOnUnusableOutput() {
        XCTAssertNil(SystemExtensionsParser.parse(""))
        XCTAssertNil(SystemExtensionsParser.parse("systemextensionsctl: error"))
    }

    func testSystemExtensionsAnalyzerReportsThirdPartyAndDisabledHonestly() {
        let network = SystemExtensionInfo(
            id: "n", category: .network, teamID: "T1", bundleID: "com.vendor.vpn.ext",
            version: "1.0/1", name: "Vendor VPN", state: .enabled)
        let endpoint = SystemExtensionInfo(
            id: "e", category: .endpointSecurity, teamID: "T2", bundleID: "com.vendor.agent.ext",
            version: "2.0/2", name: "Agent", state: .disabled)
        let apple = SystemExtensionInfo(
            id: "a", category: .other, teamID: "0000000000", bundleID: "com.apple.something",
            version: "1/1", name: "Apple", state: .enabled)
        let report = SystemExtensionsAnalyzer.report(extensions: [network, endpoint, apple])
        XCTAssertTrue(report.readable)
        XCTAssertEqual(report.thirdParty.count, 2)
        XCTAssertEqual(report.networkCount, 1)
        XCTAssertEqual(report.endpointCount, 1)
        XCTAssertTrue(report.findings.contains { $0.kind == .networkExtensions })
        XCTAssertTrue(report.findings.contains { $0.kind == .endpointExtensions })
        XCTAssertTrue(report.findings.contains { $0.kind == .disabledExtensions })
        XCTAssertFalse(report.findings.contains { $0.kind == .noneThirdParty })

        let unreadable = SystemExtensionsAnalyzer.report(extensions: nil)
        XCTAssertFalse(unreadable.readable)
        XCTAssertTrue(unreadable.findings.contains { $0.kind == .unreadable })
        XCTAssertFalse(unreadable.findings.contains { $0.kind == .noneThirdParty })

        let onlyApple = SystemExtensionsAnalyzer.report(extensions: [apple])
        XCTAssertTrue(onlyApple.findings.contains { $0.kind == .noneThirdParty })
    }
}
