import XCTest

final class FirewallExposureAuditTests: XCTestCase {
    func testGlobalStateParsesNumberAndLocalizedWording() {
        XCTAssertEqual(
            SocketFilterFirewallParser.parseGlobalState("Firewall is enabled. (State = 1) \n"),
            .limitConnections)
        XCTAssertEqual(
            SocketFilterFirewallParser.parseGlobalState("Firewall is disabled. (State = 0)"),
            .off)
        XCTAssertEqual(
            SocketFilterFirewallParser.parseGlobalState(
                "Firewall is blocking all non-essential incoming connections. (State = 2)"),
            .blockAll)
        XCTAssertEqual(
            SocketFilterFirewallParser.parseGlobalState("Le pare-feu est active. (State = 1)"),
            .limitConnections)
        XCTAssertEqual(
            SocketFilterFirewallParser.parseGlobalState(
                "Firewall is set to block all non-essential incoming connections"),
            .blockAll)
        XCTAssertNil(SocketFilterFirewallParser.parseGlobalState("(State = 7)"))
        XCTAssertNil(SocketFilterFirewallParser.parseGlobalState("nope"))
    }

    func testBlockAllAndStealthWordingVariants() {
        XCTAssertEqual(SocketFilterFirewallParser.parseBlockAll("Block all DISABLED!"), false)
        XCTAssertEqual(
            SocketFilterFirewallParser.parseBlockAll(
                "Firewall has block all state set to disabled."), false)
        XCTAssertEqual(SocketFilterFirewallParser.parseBlockAll("Block all ENABLED"), true)
        XCTAssertEqual(
            SocketFilterFirewallParser.parseStealth("Stealth mode disabled"), false)
        XCTAssertEqual(
            SocketFilterFirewallParser.parseStealth("Firewall stealth mode is off"), false)
        XCTAssertEqual(SocketFilterFirewallParser.parseStealth("Stealth mode ENABLED"), true)
        XCTAssertNil(SocketFilterFirewallParser.parseStealth("unknown"))
    }

    func testAllowSignedReadsBothLinesInAnyOrder() {
        let text = """
            Automatically allow downloaded signed software DISABLED
            Automatically allow signed built-in software ENABLED
            """
        let parsed = SocketFilterFirewallParser.parseAllowSigned(text)
        XCTAssertEqual(parsed.builtin, true)
        XCTAssertEqual(parsed.downloaded, false)
        let single = SocketFilterFirewallParser.parseAllowSigned(
            "Automatically allow signed built-in software ENABLED")
        XCTAssertEqual(single.builtin, true)
        XCTAssertNil(single.downloaded)
    }

    func testSystemProfilerJSONParsesStableTokensAndTrims() throws {
        let json = """
            {"SPFirewallDataType":[{
              "_name":" spfirewall_settings ",
              "spfirewall_globalstate":" spfirewall_globalstate_limit_connections ",
              "spfirewall_stealthenabled":" No ",
              "spfirewall_loggingenabled":" Yes "
            }]}
            """
        let snapshot = try XCTUnwrap(FirewallSystemProfilerParser.parse(json))
        XCTAssertEqual(snapshot.state, .limitConnections)
        XCTAssertEqual(snapshot.stealth, false)
        XCTAssertEqual(snapshot.logging, true)
        let localized = """
            {"SPFirewallDataType":[{
              "spfirewall_globalstate":"spfirewall_globalstate_allow_all",
              "spfirewall_stealthenabled":"Nein"
            }]}
            """
        let other = try XCTUnwrap(FirewallSystemProfilerParser.parse(localized))
        XCTAssertEqual(other.state, .off)
        XCTAssertNil(other.stealth)
    }

    func testListenerParserClassifiesScopesAndSkipsEstablished() {
        let text = """
            Proto Recv-Q Send-Q  Local Address   Foreign Address  (state)  rxbytes txbytes rhiwat shiwat    pid   epid  state    options      gencnt   flags  flags1 usecnt rtncnt fltrs
            tcp4       0      0  *.22            *.*              LISTEN         0       0 131072 131072      1      0 0x0180 0x00000006 0x1    0x0  0x0      1      0 000000
            tcp4       0      0  127.0.0.1.5432  127.0.0.1.51234  ESTABLISHED    0       0 131072 131072   1803      0 0x0180 0x00000006 0x1    0x0  0x0      1      0 000000
            tcp6       0      0  ::1.631         *.*              LISTEN         0       0 131072 131072     42      0 0x0180 0x00000006 0x1    0x0  0x0      1      0 000000
            tcp6       0      0  fe80::aede:48ff:.49156 *.*       LISTEN         0       0 131072 131072     77      0 0x0180 0x00000006 0x1    0x0  0x0      1      0 000000
            tcp46      0      0  *.9090          *.*              LISTEN         0       0 131072 131072  85516      0 0x0180 0x00000006 0x1    0x0  0x0      1      0 000000
            """
        let listeners = TCPListenerParser.parse(text)
        XCTAssertEqual(listeners.count, 4)
        let ssh = listeners.first { $0.port == 22 }
        XCTAssertEqual(ssh?.scope, .wildcard)
        XCTAssertEqual(ssh?.pid, 1)
        let loopback = listeners.first { $0.port == 5432 }
        XCTAssertNil(loopback)
        XCTAssertEqual(listeners.first { $0.port == 631 }?.scope, .loopback)
        XCTAssertEqual(listeners.first { $0.port == 49156 }?.scope, .linkLocal)
        XCTAssertEqual(listeners.first { $0.port == 9090 }?.scope, .wildcard)
        XCTAssertEqual(listeners.first { $0.port == 9090 }?.pid, 85516)
    }

    func testListenerParserHandlesHeaderlessMacOS26ProcessColumn() {
        let text = """
            tcp4 0 0 *.8080 *.* LISTEN 0 0 131072 131072 process:4242 eprocess:1
            """
        let listeners = TCPListenerParser.parse(text)
        XCTAssertEqual(listeners.count, 1)
        XCTAssertEqual(listeners.first?.pid, 4242)
        XCTAssertEqual(listeners.first?.scope, .wildcard)
    }

    func testRemoteLoginParser() {
        XCTAssertEqual(SSHLaunchdParser.parse("Could not find service \"com.openssh.sshd\""), false)
        XCTAssertEqual(
            SSHLaunchdParser.parse(
                "system/com.openssh.sshd = {\n state = not running\n path = /System/Library/LaunchDaemons/ssh.plist\n}"
            ), true)
        XCTAssertNil(SSHLaunchdParser.parse(""))
    }

    func testAnalyzerReportsWildcardListenersAndPfUndetermined() {
        let listeners = [
            TCPListener(
                id: "a", proto: "tcp4", address: "*", port: 22, scope: .wildcard, pid: 1),
            TCPListener(
                id: "b", proto: "tcp4", address: "127.0.0.1", port: 5000, scope: .loopback,
                pid: 200),
        ]
        let report = FirewallExposureAnalyzer.report(
            state: .off, stealth: false, listeners: listeners, remoteLoginLoaded: true)
        let kinds = Set(report.findings.map(\.kind))
        XCTAssertTrue(kinds.contains(.summary))
        XCTAssertTrue(kinds.contains(.firewallOff))
        XCTAssertTrue(kinds.contains(.stealthOff))
        XCTAssertTrue(kinds.contains(.pfUndetermined))
        XCTAssertTrue(kinds.contains(.wildcardListeners))
        XCTAssertTrue(kinds.contains(.remoteLoginLoaded))
        XCTAssertEqual(report.wildcardListenerCount, 1)
        let wildcardText = report.findings.first { $0.kind == .wildcardListeners }?.text ?? ""
        XCTAssertTrue(wildcardText.contains("22 (pid 1)"))
        XCTAssertFalse(wildcardText.contains("5000"))
    }

    func testUndeterminedIsNotReportedAsOff() {
        let report = FirewallExposureAnalyzer.report(state: .undetermined)
        let kinds = Set(report.findings.map(\.kind))
        XCTAssertTrue(kinds.contains(.firewallUndetermined))
        XCTAssertFalse(kinds.contains(.firewallOff))
    }
}
