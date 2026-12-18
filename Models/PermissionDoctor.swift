import Foundation

/// One of the three independent permission-related checks. A check reports
/// what was observed, not a system switch it cannot read.
struct PermissionCheck: Identifiable, Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case location
        case localNetwork
        case wifiAPI
    }

    enum State: String, Equatable, Sendable {
        case ok
        case needsAttention
        case unknown
        case unavailable
    }

    let kind: Kind
    let state: State
    let title: String
    let detail: String

    var id: String { kind.rawValue }
}

struct PermissionDoctorReport: Equatable, Sendable {
    enum Summary: String, Equatable, Sendable {
        case allClear
        case needsAttention
        case inconclusive
    }

    let generatedAt: Date
    let checks: [PermissionCheck]
    let summary: Summary

    var summaryText: String {
        switch summary {
        case .allClear:
            return String(localized: "All three permission checks passed.")
        case .needsAttention:
            return String(localized: "At least one permission check needs attention.")
        case .inconclusive:
            return String(localized: "Some permission checks could not be determined.")
        }
    }
}

/// Builds the permission report from three separate observations:
/// Location authorization, a Bonjour local-network probe, and the CoreWLAN
/// API status. macOS does not expose the Local Network switch to apps, so a
/// probe result is never shown as an on/off setting.
enum PermissionDoctor {
    enum LocationStatus: Equatable, Sendable {
        case granted
        case denied
        case undecided
    }

    enum LocalNetworkStatus: Equatable, Sendable {
        case available
        case policyDenied
        case inconclusive
    }

    enum WiFiStatus: Equatable, Sendable {
        case available(interfaceName: String, isPoweredOn: Bool?, ssidReadable: Bool?)
        case noInterface
        case error(String)
    }

    static func evaluate(
        location: LocationStatus,
        localNetwork: LocalNetworkStatus,
        wifi: WiFiStatus,
        at now: Date = Date()
    ) -> PermissionDoctorReport {
        let checks = [
            locationCheck(location),
            localNetworkCheck(localNetwork),
            wifiCheck(wifi),
        ]
        let summary: PermissionDoctorReport.Summary
        if checks.contains(where: { $0.state == .needsAttention }) {
            summary = .needsAttention
        } else if checks.allSatisfy({ $0.state == .ok }) {
            summary = .allClear
        } else {
            summary = .inconclusive
        }
        return PermissionDoctorReport(generatedAt: now, checks: checks, summary: summary)
    }

    private static func locationCheck(_ status: LocationStatus) -> PermissionCheck {
        switch status {
        case .granted:
            return PermissionCheck(
                kind: .location, state: .ok,
                title: String(localized: "Location Services"),
                detail: String(
                    localized:
                        "Location access is granted. macOS can show Wi-Fi names and channels to LanFi."
                ))
        case .denied:
            return PermissionCheck(
                kind: .location, state: .needsAttention,
                title: String(localized: "Location Services"),
                detail: String(
                    localized:
                        "Location access is denied or restricted. Wi-Fi names stay hidden until you allow LanFi in System Settings → Privacy & Security → Location Services."
                ))
        case .undecided:
            return PermissionCheck(
                kind: .location, state: .unknown,
                title: String(localized: "Location Services"),
                detail: String(
                    localized:
                        "macOS has not been asked for Location access yet. Press Allow Access to show the system prompt."
                ))
        }
    }

    private static func localNetworkCheck(_ status: LocalNetworkStatus) -> PermissionCheck {
        switch status {
        case .available:
            return PermissionCheck(
                kind: .localNetwork, state: .ok,
                title: String(localized: "Local Network"),
                detail: String(
                    localized:
                        "A Bonjour browse succeeded, so local network traffic is not blocked right now. macOS does not expose the Local Network switch to apps; this is a probe result, not the setting."
                ))
        case .policyDenied:
            return PermissionCheck(
                kind: .localNetwork, state: .needsAttention,
                title: String(localized: "Local Network"),
                detail: String(
                    localized:
                        "macOS refused the Bonjour browse with a policy error. Local Network access is likely off for LanFi. Enable it in System Settings → Privacy & Security → Local Network, then check again."
                ))
        case .inconclusive:
            return PermissionCheck(
                kind: .localNetwork, state: .unknown,
                title: String(localized: "Local Network"),
                detail: String(
                    localized:
                        "The Bonjour browse did not finish in time, so Local Network access is unknown. This does not prove that access is off."
                ))
        }
    }

    private static func wifiCheck(_ status: WiFiStatus) -> PermissionCheck {
        switch status {
        case .available(let interfaceName, let isPoweredOn, let ssidReadable):
            let power: String
            if let isPoweredOn {
                power =
                    isPoweredOn
                    ? String(localized: "Wi-Fi is on.") : String(localized: "Wi-Fi is off.")
            } else {
                power = String(localized: "Power state was not reported.")
            }
            let nameState =
                ssidReadable == true
                ? String(localized: "A network name is readable.")
                : ssidReadable == false
                    ? String(
                        localized:
                            "No network name is readable; this can be normal when not connected."
                    )
                    : ""
            return PermissionCheck(
                kind: .wifiAPI, state: .ok,
                title: String(localized: "Wi-Fi API"),
                detail: String(
                    format: String(localized: "CoreWLAN reports Wi-Fi interface %@. %@ %@"),
                    interfaceName, power, nameState))
        case .noInterface:
            return PermissionCheck(
                kind: .wifiAPI, state: .unavailable,
                title: String(localized: "Wi-Fi API"),
                detail: String(
                    localized:
                        "CoreWLAN reported no Wi-Fi interface. This Mac may have no Wi-Fi hardware, or the API returned nothing; this is not a permission verdict."
                ))
        case .error(let message):
            return PermissionCheck(
                kind: .wifiAPI, state: .unknown,
                title: String(localized: "Wi-Fi API"),
                detail: String(
                    format: String(
                        localized:
                            "CoreWLAN could not be queried (%@). This does not prove a permission problem."
                    ), message))
        }
    }
}
