import LanFiCore
import SwiftUI

/// One access point to follow: the BSSID is the identity, the SSID the label.
struct RadarTarget: Identifiable, Equatable {
    let bssid: String
    let ssid: String

    var id: String { bssid }
}

/// G24 — follows one BSSID with the existing smoothing and proximity bands,
/// and pulses only while the reading is fresh.
struct RadarView: View {
    let target: RadarTarget
    let onClose: () -> Void

    @State private var locator = SignalLocator(lostAfter: 3)
    @AppStorage(AppSettingsKey.signalSmoothing.rawValue)
    private var smoothingRaw = SignalSmoothingMode.exponential.rawValue
    @State private var audioEnabled = false
    @State private var lastReadingAt: Date?
    @State private var now = Date()
    @StateObject private var player = RadarPulsePlayer()

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.large) {
            header
            Divider()
            readout
            controls
        }
        .appSheet(width: DesignToken.Layout.sheetWidthCompact)
        .task { await follow() }
        .onChange(of: audioEnabled) { enabled in
            if enabled {
                syncAudio()
            } else {
                player.stop()
            }
        }
        .onDisappear { player.stop() }
    }

    private var header: some View {
        AppSheetHeader(
            icon: "dot.radiowaves.left.and.right",
            title: "AP Radar",
            subtitleText: "\(target.ssid) · \(target.bssid)"
        ) {
            Button("Stop") {
                player.stop()
                onClose()
            }
            .keyboardShortcut(.cancelAction)
        }
    }

    private var readout: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
            HStack(alignment: .firstTextBaseline, spacing: DesignToken.Spacing.medium) {
                Text(smoothedLabel)
                    .font(DesignToken.Typography.displayNumber)
                    .foregroundColor(tint)
                VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                    Text(LocalizedStringKey(locator.state.proximity.label))
                        .font(Theme.Typography.cardTitle)
                    if let trend = locator.state.trendLabel {
                        Text(trend)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                Spacer()
            }

            Text(LocalizedStringKey(locator.state.proximity.advice))
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)

            if isStale {
                Text(
                    String(
                        format: String(localized: "Stale — no reading for %@"),
                        ageText)
                )
                .font(Theme.Typography.captionEmphasis)
                .foregroundColor(AppPalette.warning)
            }
        }
    }

    private var controls: some View {
        HStack(spacing: DesignToken.Spacing.medium) {
            Toggle("Pulse audio", isOn: $audioEnabled)
                .toggleStyle(.switch)
                .controlSize(.small)
            if let interval = player.interval, player.isPlaying {
                Text(
                    String(
                        format: String(localized: "One pulse every %@ s"),
                        String(format: "%.2f", interval))
                )
                .font(.caption2.monospacedDigit())
                .foregroundColor(.secondary)
            }
            Spacer()
        }
    }

    // MARK: - Sampling

    /// Follows the target at the scanner's own cadence. When it is not in the
    /// scan, the locator is ticked so the reading ages out instead of freezing.
    private var smoothing: SignalSmoothingMode {
        SignalSmoothingMode(rawValue: smoothingRaw) ?? .exponential
    }

    private func follow() async {
        locator = SignalLocator(lostAfter: 3, smoothing: smoothing)
        let scanner = WiFiScanner()
        while !Task.isCancelled {
            let timestamp = Date()
            now = timestamp
            let networks = (try? await scanner.scan()) ?? []
            if let reading = networks.first(where: {
                $0.bssid.caseInsensitiveCompare(target.bssid) == .orderedSame
            }) {
                locator.ingest(rssi: reading.signal, at: timestamp)
                lastReadingAt = timestamp
            } else {
                locator.tick(at: timestamp)
            }
            syncAudio()
            try? await Task.sleep(nanoseconds: 250_000_000)
        }
    }

    /// Audio follows the smoothed reading only while it is fresh; stale means
    /// silence, not a slow pulse.
    private func syncAudio() {
        guard audioEnabled, !isStale else {
            player.stop()
            return
        }
        player.update(interval: RadarPulse.interval(forSmoothedRSSI: locator.state.smoothedRSSI))
    }

    // MARK: - Presentation

    private var smoothedLabel: String {
        guard let rssi = locator.state.smoothedRSSI, !isStale else { return "—" }
        return "\(Int(rssi.rounded())) dBm"
    }

    private var isStale: Bool {
        RadarPulse.isStale(lastSampleAt: lastReadingAt, now: now)
    }

    private var ageText: String {
        guard let lastReadingAt else { return "—" }
        let seconds = max(0, Int(now.timeIntervalSince(lastReadingAt).rounded()))
        return "\(seconds) s"
    }

    private var tint: Color {
        switch locator.state.proximity {
        case .strong: return AppPalette.ok
        case .good: return AppPalette.ok
        case .fair: return AppPalette.warning
        case .far: return AppPalette.danger
        case .lost: return .secondary
        }
    }
}
