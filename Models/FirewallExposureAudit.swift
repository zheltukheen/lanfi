import Foundation

enum AppFirewallState: String, Equatable, Sendable {
    case off
    case limitConnections
    case blockAll
    case undetermined

    var label: String {
        switch self {
        case .off: return String(localized: "off")
        case .limitConnections: return String(localized: "limiting incoming")
        case .blockAll: return String(localized: "block all")
        case .undetermined: return String(localized: "not determined")
        }
    }
}

struct TCPListener: Identifiable, Equatable, Sendable {
    enum Scope: String, Equatable, Sendable {
        case wildcard
        case loopback
        case linkLocal
        case interfaceAddress
    }

    let id: String
    let proto: String
    let address: String
    let port: Int
    let scope: Scope
    let pid: Int?
}

struct FirewallExposureFinding: Identifiable, Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case summary
        case firewallOff
        case firewallLimited
        case firewallBlockAll
        case firewallUndetermined
        case stealthOff
        case pfUndetermined
        case wildcardListeners
        case remoteLoginLoaded
        case remoteLoginAbsent
    }

    let kind: Kind
    let text: String

    var id: String { "\(kind.rawValue)-\(text)" }
}

struct FirewallExposureReport: Equatable, Sendable {
    let generatedAt: Date
    let state: AppFirewallState
    let blockAll: Bool?
    let stealth: Bool?
    let allowBuiltin: Bool?
    let allowDownloaded: Bool?
    let listeners: [TCPListener]
    let remoteLoginLoaded: Bool?
    let findings: [FirewallExposureFinding]

    var wildcardListenerCount: Int {
        listeners.filter { $0.scope == .wildcard }.count
    }

    var caveat: String {
        String(
            localized:
                "Read-only view of the Application Firewall, TCP listeners and the Remote Login launchd job. Packet filter (pf) rules and actual inbound reachability were not measured; a listener bound to all interfaces may still be blocked by pf or the network."
        )
    }
}

enum SocketFilterFirewallParser {
    static func parseGlobalState(_ text: String) -> AppFirewallState? {
        if let state = firstCapture(in: text, pattern: #"\(State\s*=\s*(\d+)\)"#),
            let value = Int(state)
        {
            switch value {
            case 0: return .off
            case 1: return .limitConnections
            case 2: return .blockAll
            default: return nil
            }
        }
        let lower = text.lowercased()
        if lower.contains("block all non-essential incoming connections") { return .blockAll }
        if lower.contains("enabled") { return .limitConnections }
        if lower.contains("disabled") { return .off }
        return nil
    }

    static func parseBlockAll(_ text: String) -> Bool? {
        parseEnabledDisabled(text)
    }

    static func parseStealth(_ text: String) -> Bool? {
        let lower = text.lowercased()
        if lower.contains("off") || lower.contains("disabled") { return false }
        if lower.contains("on") || lower.contains("enabled") { return true }
        return nil
    }

    static func parseAllowSigned(_ text: String) -> (builtin: Bool?, downloaded: Bool?) {
        var builtin: Bool? = nil
        var downloaded: Bool? = nil
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = rawLine.lowercased()
            guard let value = parseEnabledDisabled(String(line)) else { continue }
            if line.contains("built-in") || line.contains("builtin") {
                builtin = value
            } else if line.contains("downloaded") {
                downloaded = value
            } else if builtin == nil {
                builtin = value
            } else if downloaded == nil {
                downloaded = value
            }
        }
        return (builtin, downloaded)
    }

    private static func parseEnabledDisabled(_ text: String) -> Bool? {
        let lower = text.lowercased()
        if lower.contains("disabled") { return false }
        if lower.contains("enabled") { return true }
        return nil
    }

    private static func firstCapture(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let range = NSRange(text.startIndex..., in: text)
        guard let match = regex.firstMatch(in: text, range: range),
            match.numberOfRanges > 1,
            let capture = Range(match.range(at: 1), in: text)
        else { return nil }
        return String(text[capture])
    }
}

enum FirewallSystemProfilerParser {
    struct Snapshot: Equatable, Sendable {
        let state: AppFirewallState
        let stealth: Bool?
        let logging: Bool?
    }

    static func parse(_ text: String) -> Snapshot? {
        guard let data = text.data(using: .utf8),
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let entries = root["SPFirewallDataType"] as? [[String: Any]],
            let first = entries.first
        else { return nil }

        let global = (first["spfirewall_globalstate"] as? String ?? "")
            .trimmingCharacters(in: .whitespaces)
        let state: AppFirewallState
        switch global {
        case "spfirewall_globalstate_allow_all": state = .off
        case "spfirewall_globalstate_limit_connections": state = .limitConnections
        case "spfirewall_globalstate_block_all": state = .blockAll
        default: state = .undetermined
        }
        let stealth = yesNo(first["spfirewall_stealthenabled"] as? String)
        let logging = yesNo(first["spfirewall_loggingenabled"] as? String)
        return Snapshot(state: state, stealth: stealth, logging: logging)
    }

    private static func yesNo(_ value: String?) -> Bool? {
        guard let trimmed = value?.trimmingCharacters(in: .whitespaces).lowercased() else { return nil }
        if trimmed == "yes" || trimmed == "true" { return true }
        if trimmed == "no" || trimmed == "false" { return false }
        return nil
    }
}

enum TCPListenerParser {
    static func parse(_ text: String) -> [TCPListener] {
        var listeners: [TCPListener] = []
        var seen = Set<String>()
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespaces)
            let fields = trimmed.split(whereSeparator: { $0 == " " || $0 == "\t" }).map(String.init)
            guard fields.count >= 6 else { continue }
            let proto = fields[0]
            guard proto == "tcp4" || proto == "tcp6" || proto == "tcp46" else { continue }
            guard let stateIndex = fields.firstIndex(where: { $0 == "LISTEN" }), stateIndex >= 5 else {
                continue
            }
            let local = fields[stateIndex - 2]
            guard let (address, port) = splitAddress(local) else { continue }
            let scope = classify(address)
            var pid: Int? = nil
            let afterState = fields[(stateIndex + 1)...]
            if fields.count > 10, let value = Int(fields[10]) {
                pid = value
            } else if let pidField = afterState.first(where: { $0.hasPrefix("process:") }),
                let value = Int(pidField.dropFirst("process:".count))
            {
                pid = value
            }
            if let numericPID = afterState.first(where: { $0.hasPrefix("pid:") }),
                let value = Int(numericPID.dropFirst(4))
            {
                pid = value
            }
            let key = "\(proto)|\(address)|\(port)|\(pid ?? -1)"
            guard seen.insert(key).inserted else { continue }
            listeners.append(
                TCPListener(
                    id: key, proto: proto, address: address, port: port, scope: scope, pid: pid))
        }
        return listeners.sorted { ($0.port, $0.address) < ($1.port, $1.address) }
    }

    static func splitAddress(_ value: String) -> (String, Int)? {
        guard let dot = value.lastIndex(of: ".") else { return nil }
        let portText = value[value.index(after: dot)...]
        guard let port = Int(portText), (0...65535).contains(port) else { return nil }
        let address = String(value[..<dot])
        return (address, port)
    }

    static func classify(_ address: String) -> TCPListener.Scope {
        let lower = address.lowercased()
        if lower == "*" { return .wildcard }
        if lower == "::1" || lower.hasPrefix("127.") || lower.hasPrefix("::ffff:127.") {
            return .loopback
        }
        if lower.hasPrefix("fe80:") { return .linkLocal }
        return .interfaceAddress
    }
}

enum SSHLaunchdParser {
    static func parse(_ text: String) -> Bool? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.contains("Could not find service") || trimmed.contains("Bad request") {
            return false
        }
        if trimmed.contains("com.openssh.sshd") || trimmed.contains("state =") {
            return true
        }
        return nil
    }
}

enum FirewallExposureAnalyzer {
    static func report(
        state: AppFirewallState,
        blockAll: Bool? = nil,
        stealth: Bool? = nil,
        allowBuiltin: Bool? = nil,
        allowDownloaded: Bool? = nil,
        listeners: [TCPListener] = [],
        remoteLoginLoaded: Bool? = nil,
        at now: Date = Date()
    ) -> FirewallExposureReport {
        var findings: [FirewallExposureFinding] = []
        let wildcard = listeners.filter { $0.scope == .wildcard }
        let summaryText = String(
            format: String(
                localized:
                    "Application Firewall: %@; stealth mode: %@; %d TCP listener(s) observed (%d on all interfaces)."),
            state.label, boolLabel(stealth), listeners.count, wildcard.count)
        findings.append(FirewallExposureFinding(kind: .summary, text: summaryText))

        switch state {
        case .off:
            findings.append(
                FirewallExposureFinding(
                    kind: .firewallOff,
                    text: String(
                        localized:
                            "Application Firewall reports off. macOS is not applying per-application inbound filtering. Packet filter (pf) status was not observable."
                    )))
        case .limitConnections:
            findings.append(
                FirewallExposureFinding(
                    kind: .firewallLimited,
                    text: String(
                        localized:
                            "Application Firewall reports limiting incoming connections to allowed applications and signed software."
                    )))
        case .blockAll:
            findings.append(
                FirewallExposureFinding(
                    kind: .firewallBlockAll,
                    text: String(
                        localized:
                            "Application Firewall reports blocking all non-essential incoming connections."
                    )))
        case .undetermined:
            findings.append(
                FirewallExposureFinding(
                    kind: .firewallUndetermined,
                    text: String(
                        localized:
                            "Application Firewall state could not be read. This is not a report that the firewall is off."
                    )))
        }

        if stealth == false {
            findings.append(
                FirewallExposureFinding(
                    kind: .stealthOff,
                    text: String(
                        localized:
                            "Stealth mode reports off. The Mac answers probes to closed ports; this is a setting, not a measurement of exposure."
                    )))
        }

        findings.append(
            FirewallExposureFinding(
                kind: .pfUndetermined,
                text: String(
                    localized:
                        "Packet filter (pf) status is not observable without administrator rights. This is not a finding that pf is disabled."
                )))

        if !wildcard.isEmpty {
            let described = wildcard.prefix(8).map { listener in
                listener.pid.map { "\(listener.port) (pid \($0))" } ?? "\(listener.port)"
            }
            findings.append(
                FirewallExposureFinding(
                    kind: .wildcardListeners,
                    text: String(
                        format: String(
                            localized:
                                "TCP listeners bound to all interfaces: %@. Binding to all interfaces describes intent; reachability also depends on the firewall, pf and the network."
                        ),
                        described.joined(separator: ", "))))
        }

        if remoteLoginLoaded == true {
            findings.append(
                FirewallExposureFinding(
                    kind: .remoteLoginLoaded,
                    text: String(
                        localized:
                            "The Remote Login launchd job com.openssh.sshd is loaded. It is socket-activated and may be idle between connections."
                    )))
        } else if remoteLoginLoaded == false {
            findings.append(
                FirewallExposureFinding(
                    kind: .remoteLoginAbsent,
                    text: String(
                        localized:
                            "The Remote Login launchd job com.openssh.sshd is not loaded. This does not cover third-party remote-access tools."
                    )))
        }

        return FirewallExposureReport(
            generatedAt: now, state: state, blockAll: blockAll, stealth: stealth,
            allowBuiltin: allowBuiltin, allowDownloaded: allowDownloaded, listeners: listeners,
            remoteLoginLoaded: remoteLoginLoaded, findings: findings)
    }

    private static func boolLabel(_ value: Bool?) -> String {
        guard let value else { return String(localized: "not determined") }
        return value ? String(localized: "on") : String(localized: "off")
    }
}
