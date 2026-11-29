import Foundation

/// G5: turns a raw diff into the verdict a handover needs — which changes are
/// the ones somebody made on purpose, and which ones nobody asked for. The rules
/// stay here, without any user-facing text, so they can be tested in one place
/// and worded by the app.
public struct ScanDiffVerdict: Equatable, Sendable {
    public enum Severity: String, Sendable {
        /// A change a planner would make: a channel move, a stronger signal.
        case expected
        /// Worth a look but explainable: a bandwidth narrowing, a new radio.
        case attention
        /// Nobody chose this: weaker security, a lost AP, a signal that fell.
        case unexpected
    }

    public enum Kind: String, Sendable {
        case securityWeakened
        case securityStrengthened
        case securityChanged
        case channelChanged
        case bandwidthNarrowed
        case bandwidthWidened
        case bandChanged
        case generationChanged
        case ssidRenamed
        case signalDropped
        case signalImproved
        case appeared
        case disappeared
    }

    public struct Finding: Identifiable, Equatable, Sendable {
        public let kind: Kind
        public let severity: Severity
        public let bssid: String
        public let ssid: String
        public let from: String
        public let to: String

        public init(
            kind: Kind, severity: Severity, bssid: String, ssid: String, from: String,
            to: String
        ) {
            self.kind = kind
            self.severity = severity
            self.bssid = bssid
            self.ssid = ssid
            self.from = from
            self.to = to
        }

        public var id: String { "\(kind.rawValue)-\(bssid)" }
    }

    public let findings: [Finding]

    public init(findings: [Finding]) {
        self.findings = findings
    }

    public var unexpectedCount: Int { findings.filter { $0.severity == .unexpected }.count }
    public var attentionCount: Int { findings.filter { $0.severity == .attention }.count }
    public var expectedCount: Int { findings.filter { $0.severity == .expected }.count }
    public var isEmpty: Bool { findings.isEmpty }
}

extension ScanSnapshotDiff {
    /// Classifies the diff. A change is only "unexpected" when a planner would
    /// not have chosen it: weaker security, an AP that stopped broadcasting, a
    /// signal that fell by the diff's own threshold.
    public func verdict(rssiThreshold: Int? = nil) -> ScanDiffVerdict {
        let threshold = rssiThreshold ?? self.rssiThreshold
        var findings: [ScanDiffVerdict.Finding] = []

        for change in changed {
            switch change.field {
            case "Security":
                let from = Self.securityRank(change.from)
                let to = Self.securityRank(change.to)
                let kind: ScanDiffVerdict.Kind
                let severity: ScanDiffVerdict.Severity
                if to < from {
                    kind = .securityWeakened
                    severity = .unexpected
                } else if to > from {
                    kind = .securityStrengthened
                    severity = .expected
                } else {
                    // Same strength, different wording: Personal ↔ Enterprise.
                    kind = .securityChanged
                    severity = .attention
                }
                findings.append(
                    finding(kind, severity, change, from: change.from, to: change.to))
            case "Channel":
                findings.append(finding(.channelChanged, .expected, change))
            case "Width":
                guard let from = Int(change.from), let to = Int(change.to), from != to else {
                    continue
                }
                findings.append(
                    finding(
                        to < from ? .bandwidthNarrowed : .bandwidthWidened,
                        to < from ? .attention : .expected, change))
            case "Band":
                findings.append(finding(.bandChanged, .expected, change))
            case "Generation":
                findings.append(finding(.generationChanged, .attention, change))
            case "SSID":
                findings.append(finding(.ssidRenamed, .attention, change))
            case "Signal":
                guard let from = Self.dbm(change.from), let to = Self.dbm(change.to) else {
                    continue
                }
                let delta = to - from
                guard abs(delta) >= threshold else { continue }
                findings.append(
                    finding(
                        delta < 0 ? .signalDropped : .signalImproved,
                        delta < 0 ? .unexpected : .expected, change))
            default:
                continue
            }
        }

        for network in added {
            findings.append(
                ScanDiffVerdict.Finding(
                    kind: .appeared, severity: .attention, bssid: network.bssid,
                    ssid: network.ssid, from: "", to: ""))
        }
        for network in removed {
            findings.append(
                ScanDiffVerdict.Finding(
                    kind: .disappeared, severity: .unexpected, bssid: network.bssid,
                    ssid: network.ssid, from: "", to: ""))
        }

        let order: [ScanDiffVerdict.Severity: Int] = [
            .unexpected: 0, .attention: 1, .expected: 2,
        ]
        return ScanDiffVerdict(
            findings: findings.sorted { first, second in
                let firstOrder = order[first.severity] ?? 3
                let secondOrder = order[second.severity] ?? 3
                if firstOrder != secondOrder { return firstOrder < secondOrder }
                if first.ssid != second.ssid { return first.ssid < second.ssid }
                return first.id < second.id
            })
    }

    private func finding(
        _ kind: ScanDiffVerdict.Kind, _ severity: ScanDiffVerdict.Severity,
        _ change: FieldChange, from: String? = nil, to: String? = nil
    ) -> ScanDiffVerdict.Finding {
        ScanDiffVerdict.Finding(
            kind: kind, severity: severity, bssid: change.bssid, ssid: change.ssid,
            from: from ?? change.from, to: to ?? change.to)
    }

    /// WPA3 > WPA2 > WPA > WEP > open. A string that names none of them counts as
    /// open, so an unknown label never looks stronger than it is.
    public static func securityRank(_ text: String) -> Int {
        let lower = text.lowercased()
        if lower.contains("wpa3") { return 4 }
        if lower.contains("wpa2") { return 3 }
        if lower.contains("wpa") { return 2 }
        if lower.contains("wep") { return 1 }
        if lower.contains("open") || lower.contains("none") { return 0 }
        return 0
    }

    static func dbm(_ text: String) -> Int? {
        Int(text.trimmingCharacters(in: .whitespaces).split(separator: " ").first ?? "")
    }
}
