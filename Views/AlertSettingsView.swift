import AppKit
import LanFiCore
import SwiftUI

/// Settings → Alerts. This is the only place notifications are configured:
/// the menu bar alerts and the Wi-Fi Monitor notifications, including their
/// quiet hours, rate limit and the macOS permission button.
struct AlertSettingsView: View {
    @EnvironmentObject private var analyzer: AnalyzerViewModel

    var body: some View {
        Form {
            Section("Menu bar alerts") {
                Toggle("Weak Wi-Fi signal", isOn: binding(AppSettingsKey.alertsWeakSignal.rawValue))
                Toggle("Open networks visible", isOn: binding(AppSettingsKey.alertsOpenNetwork.rawValue))
                Toggle("Connected channel changes", isOn: binding(AppSettingsKey.alertsChannelChange.rawValue))
            }
            MonitorNotificationSettings(monitor: analyzer.monitor)
            Section {
                Text("Weak signal alert triggers at −75 dBm for the connected network. Alerts update on each scan.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding(DesignToken.Spacing.large)
    }

    private func binding(_ key: String) -> Binding<Bool> {
        Binding(
            get: { UserDefaults.standard.object(forKey: key) as? Bool ?? true },
            set: { UserDefaults.standard.set($0, forKey: key) }
        )
    }
}

/// The Wi-Fi Monitor notification settings, rendered as sections so they sit
/// inline in Settings → Alerts instead of behind another sheet.
struct MonitorNotificationSettings: View {
    @ObservedObject var monitor: MonitorViewModel
    @State private var permissionMessage: String?
    @State private var permissionGranted = false
    @State private var consent: NotificationConsent = .undecided

    var body: some View {
        Section("Wi-Fi Monitor notifications") {
            MonitorAlertToggles(monitor: monitor)
            Text("Roaming is off by default, so a normal hand-off between access points stays quiet.")
                .font(.caption2)
                .foregroundColor(.secondary)
        }

        Section("Network scope") {
            if monitor.alerts.onlyNetworks.isEmpty {
                Text("Notifications cover every network.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            } else {
                Text("Alerts are limited to these networks.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                ForEach(monitor.alerts.onlyNetworks, id: \.self) { ssid in
                    HStack {
                        Text(ssid)
                        Spacer()
                        Button(role: .destructive) {
                            monitor.alerts.onlyNetworks.removeAll { $0 == ssid }
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                        .help("Remove network")
                        .accessibilityLabel("Remove network")
                    }
                }
            }

            let candidates = monitor.knownSSIDs.filter {
                !monitor.alerts.onlyNetworks.contains($0)
            }
            if !candidates.isEmpty {
                Menu("Add network") {
                    ForEach(candidates, id: \.self) { ssid in
                        Button(ssid) { monitor.alerts.onlyNetworks.append(ssid) }
                    }
                }
            }
        }

        Section("Quiet hours") {
            Toggle("Enable quiet hours", isOn: $monitor.alerts.quietHoursEnabled)
            if monitor.alerts.quietHoursEnabled {
                HStack {
                    Picker("From", selection: $monitor.alerts.quietStartHour) {
                        ForEach(0..<24, id: \.self) { hour in
                            Text(hourLabel(hour)).tag(hour)
                        }
                    }
                    Picker("To", selection: $monitor.alerts.quietEndHour) {
                        ForEach(0..<24, id: \.self) { hour in
                            Text(hourLabel(hour)).tag(hour)
                        }
                    }
                }
                Text("Overnight ranges are supported, for example 22:00 to 07:00.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }

        Section("Rate limit") {
            Picker("Minimum interval", selection: $monitor.alerts.cooldownMinutes) {
                Text("Off").tag(0)
                Text("5 minutes").tag(5)
                Text("15 minutes").tag(15)
                Text("30 minutes").tag(30)
                Text("1 hour").tag(60)
            }
        }

        Section("Permission") {
            LabeledContent("Notifications") {
                StatusPill(
                    text: consent.title,
                    tone: consentTone)
            }
            Text(
                "LanFi asks macOS for permission only when you press the button below. Notifications stay local and are never sent to a server."
            )
            .font(.caption)
            .foregroundColor(.secondary)

            HStack {
                Button("Allow Notifications") {
                    Task {
                        let granted = await monitor.requestNotificationPermission()
                        consent = granted ? .allowed : .denied
                        permissionGranted = granted
                        permissionMessage =
                            granted
                            ? String(localized: "Notifications are allowed.")
                            : String(
                                localized:
                                    "Notifications are denied. Enable them in System Settings → Notifications → LanFi.")
                        // macOS never repeats a denied prompt, so the only
                        // remaining action is the system settings page.
                        if !granted { NotificationSettingsLink.open() }
                    }
                }
                Button("Open Notification Settings…") { NotificationSettingsLink.open() }
                if let permissionMessage {
                    Text(permissionMessage)
                        .font(.caption)
                        .foregroundColor(permissionGranted ? AppPalette.ok : AppPalette.warning)
                }
            }
        }
        .task {
            consent = await MonitorNotifier.shared.consent()
        }
    }

    private func hourLabel(_ hour: Int) -> String {
        String(format: "%02d:00", hour)
    }

    private var consentTone: StatusTone {
        switch consent {
        case .allowed: return .good
        case .denied: return .bad
        case .undecided: return .warning
        }
    }
}

/// The toggle rows themselves, shared by Settings → Alerts.
struct MonitorAlertToggles: View {
    @ObservedObject var monitor: MonitorViewModel

    var body: some View {
        ForEach(MonitorAlertToggle.allCases) { row in
            Toggle(
                LocalizedStringKey(row.title),
                isOn: Binding(
                    get: { monitor.alerts[keyPath: row.keyPath] },
                    set: { monitor.alerts[keyPath: row.keyPath] = $0 })
            )
        }
    }
}
