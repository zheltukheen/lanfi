import Foundation

/// One reason to think a network is extended by a repeater, a mesh node or a
/// hidden backhaul radio, with the confidence the scan data can support.
///
/// No 802.11 field says "this BSS is a repeater". Every rule here is an
/// inference, so each finding carries a confidence and words that state what
/// the evidence can and cannot prove.
struct MeshFinding: Identifiable, Equatable {
    enum Kind: String, CaseIterable, Sendable {
        /// The network name ends with a vendor's repeater suffix.
        case repeaterName
        /// A hidden 5 or 6 GHz BSS from the same vendor as a visible network.
        case hiddenBackhaul
        /// A radio reports high channel load with almost no stations.
        case loadedBackhaul
        /// One radio on the network has 802.11r, another does not.
        case transitionAsymmetry
        /// The same BSSID was seen on two channels.
        case sharedMAC
    }

    enum Confidence: Int, Comparable, Sendable {
        case weak = 0
        case moderate = 1
        case strong = 2

        static func < (lhs: Confidence, rhs: Confidence) -> Bool {
            lhs.rawValue < rhs.rawValue
        }

        var title: String {
            switch self {
            case .strong: return String(localized: "Strong evidence")
            case .moderate: return String(localized: "Moderate evidence")
            case .weak: return String(localized: "Weak evidence")
            }
        }
    }

    let kind: Kind
    let confidence: Confidence
    let ssid: String
    let bssids: [String]
    let detail: String

    var id: String { kind.rawValue + bssids.joined(separator: ",") }
}

/// Rules that read a scan list and report repeater evidence.
///
/// Each rule is deliberately narrow: a wrong "mesh detected" claim is worse
/// than a missed one, because the user cannot check it from the phone in their
/// hand. Rules a vendor documents are `strong`; patterns several causes produce
/// are `weak`.
enum MeshScanner {
    /// Repeater suffixes that vendors ship on the extender's default name.
    static let repeaterSuffixes = ["_ext", "_2gext", "_5gext", "_6gext", "_rpt", "_rpt5g"]

    /// A hidden BSS on these bands looks like a backhaul radio.
    static let backhaulBands: Set<WiFiBand> = [.band5, .band6]

    /// Channel load, in percent, that makes a quiet radio look like a busy one.
    static let loadedChannelThreshold = 50
    /// A backhaul radio carries other clients' traffic, so it has few of its own.
    static let backhaulStationCeiling = 2

    static func findings(in networks: [NetworkModel]) -> [MeshFinding] {
        var findings: [MeshFinding] = []
        findings.append(contentsOf: repeaterNameFindings(networks))
        findings.append(contentsOf: hiddenBackhaulFindings(networks))
        findings.append(contentsOf: loadedBackhaulFindings(networks))
        findings.append(contentsOf: transitionAsymmetryFindings(networks))
        findings.append(contentsOf: sharedMACFindings(networks))
        return findings.sorted { left, right in
            if left.confidence != right.confidence { return left.confidence > right.confidence }
            return left.ssid.localizedCaseInsensitiveCompare(right.ssid) == .orderedAscending
        }
    }

    /// The parent name of a repeater-style name, or nil when the name has no
    /// vendor suffix.
    static func parentSSID(of ssid: String) -> String? {
        let lower = ssid.lowercased()
        for suffix in repeaterSuffixes where lower.hasSuffix(suffix) {
            let parent = String(ssid.dropLast(suffix.count))
                .trimmingCharacters(in: .whitespaces)
            if !parent.isEmpty { return parent }
        }
        return nil
    }

    /// `<vendor><suffix>` is a vendor default, so the parent must also be on
    /// air. That stops a café called "Studio_Ext" from being reported.
    private static func repeaterNameFindings(_ networks: [NetworkModel]) -> [MeshFinding] {
        let names = Set(networks.map(\.ssid).filter { !$0.isEmpty })
        var findings: [MeshFinding] = []
        for network in networks {
            guard let parent = parentSSID(of: network.ssid), names.contains(parent),
                parent.caseInsensitiveCompare(network.ssid) != .orderedSame
            else { continue }
            findings.append(
                MeshFinding(
                    kind: .repeaterName,
                    confidence: .strong,
                    ssid: network.ssid,
                    bssids: [network.bssid],
                    detail: String(
                        format: String(
                            localized:
                                "%@ uses the repeater suffix vendors set on extenders, and %@ is also on air. This is strong evidence of a range extender, not proof of one."
                        ), network.ssid, parent)
                ))
        }
        return findings
    }

    /// A hidden BSS is only interesting when it shares a vendor with a visible
    /// network and sits on a band backhaul radios use.
    private static func hiddenBackhaulFindings(_ networks: [NetworkModel]) -> [MeshFinding] {
        let visibleVendors = Set(
            networks.filter { !$0.ssid.isEmpty && $0.vendor != "-" }.map(\.vendor))
        var findings: [MeshFinding] = []
        for network in networks where network.ssid.isEmpty && backhaulBands.contains(network.band) {
            guard network.vendor != "-", visibleVendors.contains(network.vendor) else { continue }
            let load = network.channelUtilization ?? 0
            let stations = network.stations ?? 0
            guard load >= loadedChannelThreshold, stations <= backhaulStationCeiling else {
                continue
            }
            findings.append(
                MeshFinding(
                    kind: .hiddenBackhaul,
                    confidence: .moderate,
                    ssid: network.vendor,
                    bssids: [network.bssid],
                    detail: String(
                        format: String(
                            localized:
                                "A hidden network on channel %lld reports %lld%% channel load with %lld stations and shares the %@ vendor with a visible network. That is what a backhaul radio looks like, but a printer or an IoT hub looks the same from a scan."
                        ), network.channel, load, stations, network.vendor)
                ))
        }
        return findings
    }

    /// One radio of a network is busy while its siblings are not.
    private static func loadedBackhaulFindings(_ networks: [NetworkModel]) -> [MeshFinding] {
        var findings: [MeshFinding] = []
        for group in Dictionary(grouping: networks.filter { !$0.ssid.isEmpty }, by: \.ssid).values {
            guard group.count > 1 else { continue }
            let quiet = group.filter { ($0.stations ?? 0) > backhaulStationCeiling }
            guard !quiet.isEmpty else { continue }
            for network in group {
                guard let load = network.channelUtilization,
                    load >= loadedChannelThreshold,
                    (network.stations ?? 0) <= backhaulStationCeiling
                else { continue }
                findings.append(
                    MeshFinding(
                        kind: .loadedBackhaul,
                        confidence: .moderate,
                        ssid: network.ssid,
                        bssids: [network.bssid],
                        detail: String(
                            format: String(
                                localized:
                                    "This radio on channel %lld reports %lld%% channel load with %lld stations, while another radio of %@ carries more. A busy backhaul looks like this, and so does an access point sitting in interference."
                            ), network.channel, load, network.stations ?? 0, network.ssid)
                    ))
            }
        }
        return findings
    }

    /// Meraki documents that its mesh repeaters do not support 802.11r. The
    /// same asymmetry appears wherever fast transition is simply turned off on
    /// one radio, so the finding stays weak.
    private static func transitionAsymmetryFindings(_ networks: [NetworkModel]) -> [MeshFinding] {
        var findings: [MeshFinding] = []
        for group in Dictionary(grouping: networks.filter { !$0.ssid.isEmpty }, by: \.ssid).values {
            let flags = group.compactMap { network in network.fastTransition.map { (network, $0) } }
            guard flags.contains(where: { $0.1 }), flags.contains(where: { !$0.1 }) else {
                continue
            }
            for network in group where network.fastTransition == false {
                findings.append(
                    MeshFinding(
                        kind: .transitionAsymmetry,
                        confidence: .weak,
                        ssid: network.ssid,
                        bssids: [network.bssid],
                        detail: String(
                            format: String(
                                localized:
                                    "%@ does not advertise 802.11r fast transition on channel %lld, while another radio of the same network does. Meraki mesh repeaters behave this way, and so does any access point where fast transition is turned off."
                            ), network.ssid, network.channel)
                    ))
            }
        }
        return findings
    }

    /// One radio cannot serve two channels at once. The usual causes are a
    /// channel change between scans and stale scan data, so this is weak
    /// evidence and never called a repeater.
    private static func sharedMACFindings(_ networks: [NetworkModel]) -> [MeshFinding] {
        var findings: [MeshFinding] = []
        for group in Dictionary(grouping: networks, by: { $0.bssid.lowercased() }).values {
            let channels = Array(Set(group.map(\.channel))).sorted()
            guard group.count > 1, channels.count > 1, let first = group.first else {
                continue
            }
            findings.append(
                MeshFinding(
                    kind: .sharedMAC,
                    confidence: .weak,
                    ssid: first.displaySSID,
                    bssids: [first.bssid],
                    detail: String(
                        format: String(
                            localized:
                                "%@ was seen on channels %@. One radio cannot do that: the usual cause is a channel change between scans or stale scan data, and sometimes two devices share a MAC address. It is not by itself evidence of a repeater."
                        ), first.bssid, channels.map(String.init).joined(separator: ", "))
                ))
        }
        return findings
    }
}
