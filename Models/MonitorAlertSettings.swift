import Foundation

struct MonitorAlertSettings: Codable, Equatable {
    var weakSignal: Bool = true
    var disconnect: Bool = true
    var roam: Bool = false
    var channelChange: Bool = false
    var securityChange: Bool = true
    var deauthBurst: Bool = true
    var roamingFailure: Bool = true
    /// P3.7
    var gatewayChange: Bool = true
    var dnsMismatch: Bool = true
    /// P3.4
    var vpnDrop: Bool = true
    var vpnLeak: Bool = true
    /// G6: a BSSID outside the environment baseline appeared.
    var newAccessPoint: Bool = true

    var quietHoursEnabled: Bool = false
    var quietStartHour: Int = 22
    var quietEndHour: Int = 7
    var cooldownMinutes: Int = 5
    /// SSIDs that may raise notifications. Empty means every network, so an
    /// existing install keeps alerting exactly as before.
    var onlyNetworks: [String] = []

    static let `default` = MonitorAlertSettings()

    /// Scope filter for the networks the user cares about. Events carry the
    /// SSID they happened on, including gateway/DNS events from the guards, so
    /// one list covers both the connected-link monitor and the external ones.
    func allows(ssid: String) -> Bool {
        onlyNetworks.isEmpty || onlyNetworks.contains(ssid)
    }

    var anyEnabled: Bool {
        weakSignal || disconnect || roam || channelChange || securityChange || deauthBurst
            || roamingFailure || gatewayChange || dnsMismatch || vpnDrop || vpnLeak
            || newAccessPoint
    }

    func isEnabled(for kind: MonitorEventKind) -> Bool {
        switch kind {
        case .weakSignal: return weakSignal
        case .disconnected: return disconnect
        case .roamed: return roam
        case .channelChanged: return channelChange
        case .securityChanged: return securityChange
        case .deauthBurst: return deauthBurst
        case .roamingFailure: return roamingFailure
        case .gatewayChanged: return gatewayChange
        case .dnsMismatch: return dnsMismatch
        case .vpnDropped: return vpnDrop
        case .vpnLeak: return vpnLeak
        case .newAccessPoint: return newAccessPoint
        case .connected, .connectivityCheck: return false
        }
    }

    private enum CodingKeys: String, CodingKey {
        case weakSignal, disconnect, roam, channelChange, securityChange, deauthBurst,
            roamingFailure, gatewayChange, dnsMismatch, vpnDrop, vpnLeak, newAccessPoint
        case quietHoursEnabled, quietStartHour, quietEndHour, cooldownMinutes
        case onlyNetworks
    }

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        weakSignal = try container.decodeIfPresent(Bool.self, forKey: .weakSignal) ?? true
        disconnect = try container.decodeIfPresent(Bool.self, forKey: .disconnect) ?? true
        roam = try container.decodeIfPresent(Bool.self, forKey: .roam) ?? false
        channelChange = try container.decodeIfPresent(Bool.self, forKey: .channelChange) ?? false
        securityChange = try container.decodeIfPresent(Bool.self, forKey: .securityChange) ?? true
        deauthBurst = try container.decodeIfPresent(Bool.self, forKey: .deauthBurst) ?? true
        roamingFailure =
            try container.decodeIfPresent(Bool.self, forKey: .roamingFailure) ?? true
        gatewayChange = try container.decodeIfPresent(Bool.self, forKey: .gatewayChange) ?? true
        dnsMismatch = try container.decodeIfPresent(Bool.self, forKey: .dnsMismatch) ?? true
        vpnDrop = try container.decodeIfPresent(Bool.self, forKey: .vpnDrop) ?? true
        vpnLeak = try container.decodeIfPresent(Bool.self, forKey: .vpnLeak) ?? true
        newAccessPoint =
            try container.decodeIfPresent(Bool.self, forKey: .newAccessPoint) ?? true
        quietHoursEnabled =
            try container.decodeIfPresent(Bool.self, forKey: .quietHoursEnabled) ?? false
        quietStartHour = try container.decodeIfPresent(Int.self, forKey: .quietStartHour) ?? 22
        quietEndHour = try container.decodeIfPresent(Int.self, forKey: .quietEndHour) ?? 7
        cooldownMinutes = try container.decodeIfPresent(Int.self, forKey: .cooldownMinutes) ?? 5
        onlyNetworks =
            try container.decodeIfPresent([String].self, forKey: .onlyNetworks) ?? []
    }

    func isQuiet(at date: Date, calendar: Calendar = .current) -> Bool {
        guard quietHoursEnabled else { return false }
        let start = max(0, min(23, quietStartHour))
        let end = max(0, min(23, quietEndHour))
        guard start != end else { return false }

        let hour = calendar.component(.hour, from: date)
        if start < end {
            return hour >= start && hour < end
        }
        return hour >= start || hour < end
    }
}

/// One row of the "Notify me about" list, rendered by Settings → Alerts.
enum MonitorAlertToggle: String, CaseIterable, Identifiable {
    case weakSignal
    case disconnect
    case roam
    case channelChange
    case securityChange
    case deauthBurst
    case roamingFailure
    case gatewayChange
    case dnsMismatch
    case vpnDrop
    case vpnLeak
    case newAccessPoint

    var id: String { rawValue }

    var title: String {
        switch self {
        case .weakSignal: return String(localized: "Weak signal")
        case .disconnect: return String(localized: "Disconnect")
        case .roam: return String(localized: "Roaming between access points")
        case .channelChange: return String(localized: "Channel change")
        case .securityChange: return String(localized: "Security downgrade")
        case .deauthBurst: return String(localized: "Deauth burst")
        case .roamingFailure: return String(localized: "Roaming failure")
        case .gatewayChange: return String(localized: "Gateway MAC changed")
        case .dnsMismatch: return String(localized: "DNS answer mismatch")
        case .vpnDrop: return String(localized: "VPN dropped")
        case .vpnLeak: return String(localized: "Possible VPN leak")
        case .newAccessPoint: return String(localized: "New access point since baseline")
        }
    }

    var keyPath: WritableKeyPath<MonitorAlertSettings, Bool> {
        switch self {
        case .weakSignal: return \MonitorAlertSettings.weakSignal
        case .disconnect: return \MonitorAlertSettings.disconnect
        case .roam: return \MonitorAlertSettings.roam
        case .channelChange: return \MonitorAlertSettings.channelChange
        case .securityChange: return \MonitorAlertSettings.securityChange
        case .deauthBurst: return \MonitorAlertSettings.deauthBurst
        case .roamingFailure: return \MonitorAlertSettings.roamingFailure
        case .gatewayChange: return \MonitorAlertSettings.gatewayChange
        case .dnsMismatch: return \MonitorAlertSettings.dnsMismatch
        case .vpnDrop: return \MonitorAlertSettings.vpnDrop
        case .vpnLeak: return \MonitorAlertSettings.vpnLeak
        case .newAccessPoint: return \MonitorAlertSettings.newAccessPoint
        }
    }
}

/// Decides whether an event should turn into a notification. Cooldown is per
/// event kind so a flapping signal cannot flood Notification Center.
struct MonitorAlertPolicy {
    private var lastSent: [MonitorEventKind: Date] = [:]

    mutating func shouldNotify(
        event: MonitorEvent, settings: MonitorAlertSettings, now: Date = Date(),
        calendar: Calendar = .current
    ) -> Bool {
        guard settings.isEnabled(for: event.kind) else { return false }
        guard settings.allows(ssid: event.ssid) else { return false }
        guard !settings.isQuiet(at: now, calendar: calendar) else { return false }

        let cooldown = TimeInterval(max(0, settings.cooldownMinutes)) * 60
        if let last = lastSent[event.kind], now.timeIntervalSince(last) < cooldown {
            return false
        }

        lastSent[event.kind] = now
        return true
    }
}
