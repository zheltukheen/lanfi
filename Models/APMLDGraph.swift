import Foundation

/// One affiliated link of an AP MLD (multi-link device), as the beacons
/// describe it. A scan sees beacons, not which link a client uses, so a link is
/// reported as advertised and as visible, never as "the active link".
struct APMLDLink: Identifiable, Equatable {
    /// Advertised link ID, or nil when no beacon named it.
    let linkID: Int?
    let bssid: String
    let channel: Int?
    let signal: Int?
    /// True when this BSSID is part of the current scan.
    let seenNow: Bool

    var id: String { "\(linkID.map(String.init) ?? "-")-\(bssid)" }

    var title: String {
        guard let linkID else { return String(localized: "Unknown link") }
        return String(format: String(localized: "Link %lld"), linkID)
    }
}

/// Every link of one AP MLD that the current scan can see or that a beacon
/// advertises. The full set appears only after reading every beacon that names
/// the same AP MLD address, because a beacon lists only the other links.
struct APMLDGroup: Identifiable, Equatable {
    let apMLD: String
    let ssid: String
    let links: [APMLDLink]

    var id: String { apMLD }
    var visibleCount: Int { links.filter(\.seenNow).count }
    var advertisedCount: Int { links.count }
}

/// The same link ID advertised with two different BSSIDs. One of the two
/// beacons is stale, or two devices share an AP MLD address.
struct APMLDConflict: Identifiable, Equatable {
    let apMLD: String
    let linkID: Int
    let bssids: [String]

    var id: String { "\(apMLD)-\(linkID)" }

    var detail: String {
        String(
            format: String(
                localized:
                    "Link %lld of AP MLD %@ is advertised with two BSSIDs: %@. One beacon may be stale, or two access points share one AP MLD address."
            ), linkID, apMLD, bssids.joined(separator: ", "))
    }
}

struct APMLDGraphReport: Equatable {
    let groups: [APMLDGroup]
    let conflicts: [APMLDConflict]

    var isEmpty: Bool { groups.isEmpty }
}

/// Reads the Multi-Link element from every network in a scan and joins the
/// links by AP MLD address.
enum APMLDGraph {

    static func report(networks: [NetworkModel]) -> APMLDGraphReport {
        let scanned = Dictionary(
            networks.map { ($0.bssid.uppercased(), $0) }, uniquingKeysWith: { first, _ in first })

        var order: [String] = []
        var ssidByMLD: [String: String] = [:]
        var reporters: [String: [NetworkModel]] = [:]
        var advertised: [String: [Int: [String]]] = [:]

        for network in networks {
            guard
                let info = MLOInfo.parse(
                    elements: network.informationElements, widthMHz: network.channelWidthMHz),
                let mld = info.apMLD
            else { continue }
            if reporters[mld] == nil {
                order.append(mld)
                ssidByMLD[mld] = network.displaySSID
            }
            reporters[mld, default: []].append(network)
            for link in info.links {
                guard let bssid = link.bssid?.uppercased(), !bssid.isEmpty else { continue }
                advertised[mld, default: [:]][link.linkID, default: []].append(bssid)
            }
        }

        var groups: [APMLDGroup] = []
        var conflicts: [APMLDConflict] = []

        for mld in order {
            var linkIDByBSSID: [String: Int] = [:]
            for (linkID, bssids) in advertised[mld] ?? [:] {
                let unique = Array(Set(bssids)).sorted()
                if unique.count > 1 {
                    conflicts.append(
                        APMLDConflict(apMLD: mld, linkID: linkID, bssids: unique))
                }
                if let first = unique.first { linkIDByBSSID[first] = linkID }
            }

            var links: [APMLDLink] = []
            var claimed: Set<String> = []
            for bssid in Set((advertised[mld] ?? [:]).values.flatMap { $0 }).sorted() {
                let row = scanned[bssid]
                claimed.insert(bssid)
                links.append(
                    APMLDLink(
                        linkID: linkIDByBSSID[bssid],
                        bssid: bssid,
                        channel: row?.channel,
                        signal: row?.signal,
                        seenNow: row != nil))
            }
            // The reporting AP never names its own link, so a scanned BSSID that
            // no beacon claimed is one more link with an unknown ID.
            for reporter in reporters[mld] ?? [] {
                let bssid = reporter.bssid.uppercased()
                guard !bssid.isEmpty, !claimed.contains(bssid) else { continue }
                claimed.insert(bssid)
                links.append(
                    APMLDLink(
                        linkID: linkIDByBSSID[bssid],
                        bssid: bssid,
                        channel: reporter.channel,
                        signal: reporter.signal,
                        seenNow: true))
            }

            guard !links.isEmpty else { continue }
            groups.append(
                APMLDGroup(
                    apMLD: mld,
                    ssid: ssidByMLD[mld] ?? "",
                    links: links.sorted {
                        if $0.linkID != $1.linkID {
                            return ($0.linkID ?? Int.max) < ($1.linkID ?? Int.max)
                        }
                        return $0.bssid < $1.bssid
                    }))
        }

        return APMLDGraphReport(groups: groups, conflicts: conflicts)
    }
}
