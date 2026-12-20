import XCTest

final class PrivateWiFiAndLinkMediaAuditTests: XCTestCase {
    func testHardwarePortsParserMapsWiFiAndSkipsVLANs() {
        let text = """
            Hardware Port: Ethernet Adapter (en4)
            Device: en4
            Ethernet Address: 46:2c:0f:e4:cc:ed

            Hardware Port: Wi-Fi
            Device: en0
            Ethernet Address: bc:d0:74:ae:63:8f

            Hardware Port: Thunderbolt Bridge
            Device: bridge0
            Ethernet Address: 36:7d:e0:b9:78:40

            VLAN Configurations
            ===================
            """
        let ports = HardwarePortsParser.parse(text)
        XCTAssertEqual(ports.count, 3)
        XCTAssertEqual(ports.first(where: \.isWiFi)?.device, "en0")
        XCTAssertEqual(ports.first(where: { $0.device == "en4" })?.isEthernet, true)
        let linkPorts = LinkHardwarePortsParser.parse(text)
        XCTAssertEqual(linkPorts.map(\.device), ["en4", "en0"])
    }

    func testIfconfigParserReadsMTUStatusEtherAndRunning() {
        let text = """
            lo0: flags=8049<UP,LOOPBACK,RUNNING,MULTICAST> mtu 16384
            \tinet 127.0.0.1 netmask 0xff000000
            en0: flags=8863<UP,BROADCAST,SMART,RUNNING,SIMPLEX,MULTICAST> mtu 1500
            \tether bc:d0:74:ae:63:8f
            \tstatus: active
            utun4: flags=8051<UP,POINTOPOINT,RUNNING,MULTICAST> mtu 1420
            en9: flags=8822<BROADCAST,SIMPLEX,MULTICAST> mtu 1500
            \tstatus: inactive
            """
        let interfaces = IfconfigParser.parseAll(text)
        XCTAssertEqual(interfaces.count, 4)
        XCTAssertEqual(interfaces.first { $0.name == "en0" }?.mtu, 1500)
        XCTAssertEqual(interfaces.first { $0.name == "en0" }?.ether, "bc:d0:74:ae:63:8f")
        XCTAssertEqual(interfaces.first { $0.name == "en0" }?.statusActive, true)
        XCTAssertEqual(interfaces.first { $0.name == "en0" }?.isRunning, true)
        XCTAssertEqual(interfaces.first { $0.name == "utun4" }?.mtu, 1420)
        XCTAssertEqual(interfaces.first { $0.name == "en9" }?.statusActive, false)
        XCTAssertEqual(interfaces.first { $0.name == "en9" }?.isRunning, false)
    }

    func testMediaMTUAndRouteParsers() {
        let media = MediaParser.parseNetworkSetup(
            "Current: autoselect\nActive: 1000baseT <full-duplex flow-control>\n")
        XCTAssertEqual(media.current, "autoselect")
        XCTAssertEqual(MediaParser.activeSpeedMbps(media.active), 1000)
        XCTAssertFalse(MediaParser.isHalfDuplex(media.active))

        let slow = MediaParser.parseNetworkSetup(
            "Current: 100baseTX <half-duplex>\nActive: 100baseTX <half-duplex>\n")
        XCTAssertEqual(MediaParser.activeSpeedMbps(slow.active), 100)
        XCTAssertTrue(MediaParser.isHalfDuplex(slow.active))

        let wifi = MediaParser.parseNetworkSetup("Current: autoselect\nActive: autoselect\n")
        XCTAssertNil(MediaParser.activeSpeedMbps(wifi.active))

        XCTAssertEqual(NetworkSetupMTUParser.parse("Active MTU: 1500 (Current Setting: 1500)").active, 1500)
        XCTAssertEqual(NetworkSetupMTUParser.parse("Active MTU: 1400 (Current Setting: 1500)").current, 1500)
        XCTAssertEqual(
            DefaultRouteParser.interface("   route to: default\n  interface: utun4\n"), "utun4")
    }

    func testSupportedSpeedsParsesIfconfigMinusM() {
        let text = """
            en0: flags=8863<UP> mtu 1500
            \tmedia: autoselect
            \tstatus: inactive
            \tsupported media:
            \t\tmedia autoselect
            \t\tmedia 10baseT/UTP mediaopt half-duplex
            \t\tmedia 100baseTX mediaopt full-duplex
            \t\tmedia 1000baseT mediaopt full-duplex mediaopt flow-control
            \t\tmedia 2500Base-T mediaopt full-duplex
            \t\tmedia none
            """
        XCTAssertEqual(MediaParser.supportedSpeeds(text), [10, 100, 1000, 2500])
    }

    func testMACInspectorAndPrivateWiFiVerdicts() {
        XCTAssertTrue(AddressInspector.isLocallyAdministered("c6:11:22:33:44:55"))
        XCTAssertFalse(AddressInspector.isLocallyAdministered("bc:d0:74:ae:63:8f"))
        XCTAssertTrue(AddressInspector.isMasked("02:00:00:00:00:00"))
        let wifi = HardwarePortInfo(id: "en0", portName: "Wi-Fi", device: "en0")

        let privateReport = PrivateWiFiAnalyzer.report(
            port: wifi, inUseMAC: "c6:11:22:33:44:55", hardwareMAC: "bc:d0:74:ae:63:8f")
        XCTAssertEqual(privateReport.verdict, .privateAddress)
        XCTAssertTrue(privateReport.findings.contains { $0.kind == .privateAddress })

        let hardwareReport = PrivateWiFiAnalyzer.report(
            port: wifi, inUseMAC: "bc:d0:74:ae:63:8f", hardwareMAC: "bc:d0:74:ae:63:8f")
        XCTAssertEqual(hardwareReport.verdict, .hardwareAddress)
        XCTAssertTrue(hardwareReport.findings.contains { $0.kind == .hardwareAddress })

        let maskedReport = PrivateWiFiAnalyzer.report(
            port: wifi, inUseMAC: "02:00:00:00:00:00", hardwareMAC: "bc:d0:74:ae:63:8f")
        XCTAssertEqual(maskedReport.verdict, .masked)

        let offReport = PrivateWiFiAnalyzer.report(
            port: wifi, inUseMAC: nil, hardwareMAC: "bc:d0:74:ae:63:8f")
        XCTAssertEqual(offReport.verdict, .noAddress)
        XCTAssertTrue(offReport.findings.contains { $0.kind == .noAddress })

        let noWiFi = PrivateWiFiAnalyzer.report(port: nil, inUseMAC: nil, hardwareMAC: nil)
        XCTAssertEqual(noWiFi.verdict, .noWiFi)
        XCTAssertTrue(noWiFi.findings.contains { $0.kind == .noWiFi })

        let unexpected = PrivateWiFiAnalyzer.report(
            port: wifi, inUseMAC: "a8:bb:cc:dd:ee:ff", hardwareMAC: "bc:d0:74:ae:63:8f")
        XCTAssertEqual(unexpected.verdict, .unexpectedAddress)
    }

    func testLinkMediaAnalyzerReportsSlowHalfDuplexForcedMTUAndTunnel() {
        let slow = LinkPortSnapshot(
            portName: "USB 10/100/1000 LAN", device: "en5", mtu: 1500, statusActive: true,
            mediaCurrent: "1000baseT <full-duplex>", mediaActive: "100baseTX <half-duplex>",
            activeMTU: 1400, configuredMTU: 1500, supportedSpeeds: [10, 100, 1000])
        let report = LinkMediaAnalyzer.report(
            defaultInterface: "utun4", ports: [slow], wanMTUs: ["en5": 1500, "utun4": 1460])
        XCTAssertTrue(report.findings.contains { $0.kind == .slowLink })
        XCTAssertTrue(report.findings.contains { $0.kind == .halfDuplex })
        XCTAssertTrue(report.findings.contains { $0.kind == .forcedMediaMismatch })
        XCTAssertTrue(report.findings.contains { $0.kind == .mtuDrift })
        XCTAssertTrue(report.findings.contains { $0.kind == .tunnelMTU })

        let wifi = LinkPortSnapshot(
            portName: "Wi-Fi", device: "en0", mtu: 1500, statusActive: true,
            mediaCurrent: "autoselect", mediaActive: "autoselect", activeMTU: 1500,
            configuredMTU: 1500, supportedSpeeds: [])
        let wifiReport = LinkMediaAnalyzer.report(
            defaultInterface: "en0", ports: [wifi], wanMTUs: ["en0": 1500, "utun0": 1380])
        XCTAssertTrue(wifiReport.findings.contains { $0.kind == .wifiLink })
        XCTAssertFalse(wifiReport.findings.contains { $0.kind == .slowLink })
        XCTAssertFalse(wifiReport.findings.contains { $0.kind == .tunnelMTU })

        let inactive = LinkPortSnapshot(
            portName: "Wi-Fi", device: "en0", mtu: 1500, statusActive: false,
            mediaCurrent: nil, mediaActive: nil, activeMTU: nil, configuredMTU: nil,
            supportedSpeeds: [])
        let inactiveReport = LinkMediaAnalyzer.report(
            defaultInterface: nil, ports: [inactive], wanMTUs: [:])
        XCTAssertTrue(inactiveReport.findings.contains { $0.kind == .noActivePort })
    }
}
