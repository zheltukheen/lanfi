import Foundation
import LanFiCore

/// One plain-language line about what the beacons advertise for Wi-Fi 7 and
/// 6 GHz and what the current scan can actually see.
struct WiFi7ReadinessFinding: Identifiable, Equatable {
    enum Kind: String, Equatable {
        case unseenSixGHz
        case visibleSixGHz
        case multiLink
        case wide320
        case linkConflict
        case none
    }

    let kind: Kind
    let text: String

    var id: String { "\(kind.rawValue)-\(text)" }
}

/// A readiness summary built only from beacon elements. Advertised capability
/// is not a measurement of this Mac's link: CoreWLAN does not report whether a
/// connection uses MLO, its live width or per-link readings.
struct WiFi7ReadinessReport: Equatable {
    let wiFi7Radios: Int
    let sixGHzVisible: Int
    let sixGHzAdvertised: Int
    let sixGHzUnseen: Int
    let multiLinkGroups: Int
    let advertisedLinks: Int
    let visibleLinks: Int
    let linkConflicts: Int
    let wide320Advertised: Int
    let findings: [WiFi7ReadinessFinding]

    var isEmpty: Bool {
        wiFi7Radios == 0 && sixGHzVisible == 0 && sixGHzAdvertised == 0 && multiLinkGroups == 0
    }
}

enum WiFi7ReadinessAudit {
    static func report(networks: [NetworkModel]) -> WiFi7ReadinessReport {
        let sixGHz = RNRMap.sixGHzEntries(in: networks)
        let unseen = sixGHz.filter { !$0.isVisible }
        let mld = APMLDGraph.report(networks: networks)
        let advertisedLinks = mld.groups.reduce(0) { $0 + $1.advertisedCount }
        let visibleLinks = mld.groups.reduce(0) { $0 + $1.visibleCount }

        let wiFi7Radios = Set(
            networks.filter { network in
                network.generation == .mode11be
                    || MLOInfo.parse(
                        elements: network.informationElements,
                        widthMHz: network.channelWidthMHz) != nil
            }.map { $0.bssid.uppercased() }
        ).count

        let sixGHzVisible = Set(
            networks.filter { $0.band == .band6 }.map { $0.bssid.uppercased() }
        ).count

        let wide320Advertised = Set(
            networks.filter { network in
                network.channelWidthMHz >= 320
                    || network.informationElements.contains { element in
                        element.summary.localizedCaseInsensitiveContains("320 MHz")
                            || element.detailLines.contains {
                                $0.localizedCaseInsensitiveContains("320 MHz")
                            }
                    }
            }.map { $0.bssid.uppercased() }
        ).count

        var findings: [WiFi7ReadinessFinding] = []
        if !unseen.isEmpty {
            findings.append(
                WiFi7ReadinessFinding(
                    kind: .unseenSixGHz,
                    text: String(
                        format: String(
                            localized:
                                "%lld RNR entries advertise 6 GHz radios that this scan did not hear. An advertisement is not coverage; move closer or scan from 6 GHz-capable hardware to confirm."
                        ), unseen.count)))
        }
        if sixGHzVisible > 0 {
            findings.append(
                WiFi7ReadinessFinding(
                    kind: .visibleSixGHz,
                    text: String(
                        format: String(
                            localized:
                                "Visible 6 GHz radios: %lld. CoreWLAN sees 6 GHz only when this Mac has a 6 GHz-capable radio and the region allows it."
                        ), sixGHzVisible)))
        }
        if !mld.groups.isEmpty {
            findings.append(
                WiFi7ReadinessFinding(
                    kind: .multiLink,
                    text: String(
                        format: String(
                            localized:
                                "Advertised by %lld multi-link APs: %lld links, %lld seen in this scan. macOS does not report which link this Mac uses."
                        ), mld.groups.count, advertisedLinks, visibleLinks)))
        }
        if wide320Advertised > 0 {
            findings.append(
                WiFi7ReadinessFinding(
                    kind: .wide320,
                    text: String(
                        format: String(
                            localized:
                                "320 MHz is advertised by %lld BSSIDs. A beacon states access point capability; this Mac's live link width is not readable from the scan."
                        ), wide320Advertised)))
        }
        if !mld.conflicts.isEmpty {
            findings.append(
                WiFi7ReadinessFinding(
                    kind: .linkConflict,
                    text: String(
                        format: String(
                            localized:
                                "%lld multi-link link IDs are advertised with two BSSIDs. One beacon may be stale, or two devices share one AP MLD address."
                        ), mld.conflicts.count)))
        }
        if findings.isEmpty {
            findings.append(
                WiFi7ReadinessFinding(
                    kind: .none,
                    text: String(
                        localized:
                            "No Wi-Fi 7, 6 GHz neighbour report or multi-link element is present in this scan."
                    )))
        }

        return WiFi7ReadinessReport(
            wiFi7Radios: wiFi7Radios,
            sixGHzVisible: sixGHzVisible,
            sixGHzAdvertised: sixGHz.count,
            sixGHzUnseen: unseen.count,
            multiLinkGroups: mld.groups.count,
            advertisedLinks: advertisedLinks,
            visibleLinks: visibleLinks,
            linkConflicts: mld.conflicts.count,
            wide320Advertised: wide320Advertised,
            findings: findings
        )
    }
}
