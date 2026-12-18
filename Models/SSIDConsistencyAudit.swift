import Foundation

struct SSIDConsistencyFinding: Identifiable, Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case essGroup
        case channelInconsistency
        case securityInconsistency
        case securityVaries
        case locallyAdministered
        case malformedBSSID
        case none
    }

    let kind: Kind
    let text: String

    var id: String { "\(kind.rawValue)-\(text)" }
}

struct SSIDConsistencyReport: Equatable, Sendable {
    let networkCount: Int
    let ssidCount: Int
    let findings: [SSIDConsistencyFinding]

    var caveat: String {
        String(
            localized:
                "Findings describe one scan only and are not proof of an attacker. CoreWLAN gives no per-BSSID timestamp, so stale cache entries are possible; grouping uses the decoded SSID because raw SSID bytes are not kept."
        )
    }
}

/// Checks only what one scan can show. A second BSSID for one SSID is normal
/// multi-AP, multi-band and mesh infrastructure, so it is informational.
/// Differences are phrased as "inconsistency to verify", never as an attack.
enum SSIDConsistencyAuditAnalyzer {
    static func report(networks: [NetworkModel]) -> SSIDConsistencyReport {
        let visible = networks.filter { !$0.ssid.isEmpty && $0.ssid != "<Hidden>" }
        let groups = Dictionary(grouping: visible, by: \.ssid)
        var findings: [SSIDConsistencyFinding] = []

        for (ssid, group) in groups.sorted(by: { $0.key < $1.key }) {
            let bssids = Set(group.map { normalize($0.bssid) }.filter { !$0.isEmpty })
            if bssids.count > 1 {
                let bands = Array(Set(group.map { $0.band.label })).sorted()
                findings.append(
                    SSIDConsistencyFinding(
                        kind: .essGroup,
                        text: String(
                            format: String(
                                localized:
                                    "SSID %@ is advertised by %lld BSSIDs across %@. This is normal for multi-AP, multi-band and mesh networks."
                            ), ssid, bssids.count, bands.joined(separator: ", "))))
            }
            let securityLabels = Array(Set(group.map { $0.security }.filter { !$0.isEmpty }))
                .sorted()
            if securityLabels.count > 1 {
                findings.append(
                    SSIDConsistencyFinding(
                        kind: .securityVaries,
                        text: String(
                            format: String(
                                localized:
                                    "Security for SSID %@ differs across BSSIDs: %@. Mixed WPA2/WPA3 or OWE/Open can be legitimate; verify if unexpected."
                            ), ssid, securityLabels.joined(separator: " · "))))
            }
        }

        let byBSSID = Dictionary(
            grouping: visible.filter { !$0.bssid.isEmpty },
            by: { normalize($0.bssid) })
        for (bssid, group) in byBSSID.sorted(by: { $0.key < $1.key }) where group.count > 1 {
            let channels = Array(Set(group.map(\.channel).filter { $0 > 0 })).sorted()
            if channels.count > 1 {
                findings.append(
                    SSIDConsistencyFinding(
                        kind: .channelInconsistency,
                        text: String(
                            format: String(
                                localized:
                                    "BSSID %@ appears on channels %@ in this scan — inconsistency to verify. Some vendors reuse one virtual MAC on two radios, and the scan cache may be stale."
                            ), bssid, channels.map(String.init).joined(separator: ", "))))
            }
            let security = Array(Set(group.map { $0.security }.filter { !$0.isEmpty })).sorted()
            if security.count > 1 {
                findings.append(
                    SSIDConsistencyFinding(
                        kind: .securityInconsistency,
                        text: String(
                            format: String(
                                localized:
                                    "BSSID %@ reports different security settings (%@) in this scan — inconsistency to verify."
                            ), bssid, security.joined(separator: " · "))))
            }
        }

        var locallyAdministeredCount = 0
        var malformed: [String] = []
        for bssid in Set(networks.map { normalize($0.bssid) }.filter { !$0.isEmpty }).sorted() {
            guard let bytes = bytes(of: bssid) else {
                malformed.append(bssid)
                continue
            }
            if bytes.allSatisfy({ $0 == 0 }) || bytes[0] & 0x01 != 0 {
                malformed.append(bssid)
            } else if bytes[0] & 0x02 != 0 {
                locallyAdministeredCount += 1
            }
        }
        if locallyAdministeredCount > 0 {
            findings.append(
                SSIDConsistencyFinding(
                    kind: .locallyAdministered,
                    text: String(
                        format: String(
                            localized:
                                "%lld BSSIDs use locally administered addresses. This is informational and common for virtual, guest, mesh and hidden BSSIDs."
                        ), locallyAdministeredCount)))
        }
        for bssid in malformed {
            findings.append(
                SSIDConsistencyFinding(
                    kind: .malformedBSSID,
                    text: String(
                        format: String(
                            localized:
                                "BSSID %@ has a malformed address (unparseable, multicast or all-zero). The scan data is inconsistent."
                        ), bssid)))
        }

        if findings.isEmpty {
            findings.append(
                SSIDConsistencyFinding(
                    kind: .none,
                    text: String(
                        localized:
                            "No consistency findings in this scan. This is not a clean-network verdict; it only means this snapshot has no duplicate or malformed entries among the checked fields."
                    )))
        }

        return SSIDConsistencyReport(
            networkCount: networks.count, ssidCount: groups.count, findings: findings)
    }

    private static func normalize(_ bssid: String) -> String {
        bssid.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            .replacingOccurrences(of: "-", with: ":")
    }

    private static func bytes(of bssid: String) -> [UInt8]? {
        let parts = bssid.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 6 else { return nil }
        var result: [UInt8] = []
        for part in parts {
            guard part.count == 2, let value = UInt8(part, radix: 16) else { return nil }
            result.append(value)
        }
        return result
    }
}
