import XCTest

final class ConfigurationProfilesAndSharingExposureTests: XCTestCase {
    func testConfigurationProfilesParserReadsGroupsPayloadsAndFlags() {
        let json = """
            {
              "SPConfigurationProfileDataType": [
                {
                  "_name": "User Profiles",
                  "_items": [
                    {
                      "_name": "DNS Profile",
                      "spconfigprofile_profile_identifier": "com.example.dns",
                      "spconfigprofile_organization": "Example Org",
                      "spconfigprofile_install_source": "Manual",
                      "spconfigprofile_verification_state": "unsigned",
                      "spconfigprofile_RemovalDisallowed": "yes",
                      "_items": [
                        {"_name": "com.apple.dnsSettings.managed"},
                        {"_name": "com.apple.appstore"}
                      ]
                    }
                  ]
                }
              ]
            }
            """
        let profiles = ConfigurationProfilesParser.parse(json)
        XCTAssertEqual(profiles?.count, 1)
        let profile = profiles?[0]
        XCTAssertEqual(profile?.name, "DNS Profile")
        XCTAssertEqual(profile?.organization, "Example Org")
        XCTAssertEqual(profile?.verificationState, "unsigned")
        XCTAssertEqual(profile?.removalDisallowed, true)
        XCTAssertEqual(profile?.networkPayloadTypes, ["com.apple.dnsSettings.managed"])
    }

    func testConfigurationProfilesParserReturnsNilOnGarbageAndEmptyArrayOnNoProfiles() {
        XCTAssertNil(ConfigurationProfilesParser.parse(""))
        XCTAssertNil(ConfigurationProfilesParser.parse("{\"Other\": []}"))
        XCTAssertEqual(
            ConfigurationProfilesParser.parse("{\"SPConfigurationProfileDataType\": []}")?.count, 0)
    }

    func testConfigurationProfilesAnalyzerReportsNetworkPinnedAndUnreadable() {
        let profile = ConfigurationProfileInfo(
            id: "p", name: "Wi-Fi Profile", organization: nil,
            identifier: "com.example.wifi", installSource: "Manual",
            verificationState: nil, removalDisallowed: true,
            payloadTypes: ["com.apple.wifi.managed", "com.apple.appstore"])
        let report = ConfigurationProfilesAnalyzer.report(profiles: [profile])
        XCTAssertTrue(report.readable)
        XCTAssertEqual(report.networkProfileCount, 1)
        XCTAssertTrue(report.findings.contains { $0.kind == .networkProfile })
        XCTAssertTrue(report.findings.contains { $0.kind == .removalDisallowed })
        XCTAssertFalse(report.findings.contains { $0.kind == .noProfiles })

        let unreadable = ConfigurationProfilesAnalyzer.report(profiles: nil)
        XCTAssertFalse(unreadable.readable)
        XCTAssertTrue(unreadable.findings.contains { $0.kind == .unreadable })
        XCTAssertFalse(unreadable.findings.contains { $0.kind == .noProfiles })

        let empty = ConfigurationProfilesAnalyzer.report(profiles: [])
        XCTAssertTrue(empty.findings.contains { $0.kind == .noProfiles })
    }

    func testAirDropAndSharingJobStateParsers() {
        XCTAssertEqual(AirDropMode.parse("Everyone\n"), .everyone)
        XCTAssertEqual(AirDropMode.parse("Contacts Only"), .contactsOnly)
        XCTAssertEqual(AirDropMode.parse("Off"), .off)
        XCTAssertEqual(AirDropMode.parse("The domain/default pair does not exist"), .notSet)
        XCTAssertEqual(AirDropMode.parse(""), .notSet)
        XCTAssertEqual(AirDropMode.parse("Something"), .unknown)

        let disabledOutput = """
            \t\t"com.apple.screensharing" => disabled
            \t\t"com.apple.smbd" => enabled
            """
        XCTAssertEqual(
            SharingJobState.parse(
                printOutput: "", disabledOutput: disabledOutput,
                label: "com.apple.screensharing"), .disabledOverride)
        XCTAssertEqual(
            SharingJobState.parse(
                printOutput: "", disabledOutput: disabledOutput, label: "com.apple.smbd"),
            .enabledOverride)
        XCTAssertEqual(
            SharingJobState.parse(
                printOutput: "Bad request.\nCould not find service", disabledOutput: "",
                label: "com.apple.screensharing"), .notLoaded)
        let loadedOutput = """
            system/com.apple.smbd = {
                state = running
            }
            """
        XCTAssertEqual(
            SharingJobState.parse(
                printOutput: loadedOutput, disabledOutput: disabledOutput,
                label: "com.apple.smbd"), .loaded)
    }

    func testForwardingAndNATParsers() {
        let sysctl = """
            net.inet.ip.forwarding: 1
            net.inet6.ip6.forwarding: 0
            """
        XCTAssertEqual(IPForwardingParser.parse(sysctl), true)
        XCTAssertEqual(IPv6ForwardingParser.parse(sysctl), false)
        XCTAssertNil(IPForwardingParser.parse(""))

        XCTAssertEqual(InternetSharingNATParser.parse("{\n  NAT = {\n    Enabled => 1\n  }\n}"), true)
        XCTAssertEqual(InternetSharingNATParser.parse("{\n  NAT = {\n    Enabled => 0\n  }\n}"), false)
        XCTAssertNil(InternetSharingNATParser.parse(""))
    }

    func testSharingExposureAnalyzerReportsActiveAndQuietStates() {
        let active = SharingExposureAnalyzer.report(
            airDrop: .everyone, screenSharing: .loaded, fileSharing: .disabledOverride,
            ipForwarding: true, sharingBridgeUp: true, natEnabled: true)
        XCTAssertTrue(active.internetSharingActive)
        XCTAssertTrue(active.findings.contains { $0.kind == .internetSharingActive })
        XCTAssertTrue(active.findings.contains { $0.kind == .screenSharing })
        XCTAssertTrue(active.findings.contains { $0.kind == .airDrop })
        XCTAssertFalse(active.findings.contains { $0.kind == .noExposure })

        let forwardingOnly = SharingExposureAnalyzer.report(
            airDrop: .contactsOnly, screenSharing: .disabledOverride,
            fileSharing: .disabledOverride, ipForwarding: true)
        XCTAssertFalse(forwardingOnly.internetSharingActive)
        XCTAssertTrue(forwardingOnly.findings.contains { $0.kind == .forwardingOn })
        XCTAssertFalse(forwardingOnly.findings.contains { $0.kind == .internetSharingActive })

        let quiet = SharingExposureAnalyzer.report(
            airDrop: .notSet, screenSharing: .disabledOverride, fileSharing: .notLoaded,
            ipForwarding: false, sharingBridgeUp: false, natEnabled: nil)
        XCTAssertTrue(quiet.findings.contains { $0.kind == .noExposure })
        XCTAssertTrue(quiet.findings.contains { $0.kind == .airDrop })
    }
}
