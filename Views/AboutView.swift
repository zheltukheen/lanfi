import AppKit
import SwiftUI

struct AboutView: View {
    private var version: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "-"
    }
    private var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "-"
    }

    var body: some View {
        VStack(spacing: DesignToken.Spacing.card) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .interpolation(.high)
                .frame(width: 96, height: 96)

            VStack(spacing: DesignToken.Spacing.tight) {
                Text("LanFi")
                    .font(DesignToken.Typography.displayNumber)
                Text("Native macOS Wi‑Fi diagnostician")
                    .font(Theme.Typography.cardTitle)
                    .foregroundColor(.secondary)
                Text("Version \(version) (\(build))")
                    .font(.caption.monospaced())
                    .foregroundColor(.secondary)
            }

            Divider()

            VStack(alignment: .leading, spacing: DesignToken.Spacing.micro) {
                aboutRow("waveform.path.ecg", "Quality, channel and security analysis")
                aboutRow("network", "Wi-Fi, Ethernet, VPN, bridge and loopback interfaces")
                aboutRow("stethoscope", "Diagnostics with monitoring and history")
                aboutRow("map", "IDW survey heatmaps, walls and PDF reports")
                aboutRow("terminal", "CLI, deep links and offline pcap analysis")
                aboutRow("lock.shield", "Local data only; anonymous statistics are opt-in")
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            Divider()

            HStack(spacing: DesignToken.Spacing.large) {
                Link("GitHub", destination: URL(string: "https://github.com/zheltukheen/lanfi")!)
                Link("Releases", destination: URL(string: "https://github.com/zheltukheen/lanfi/releases")!)
                Link("Documentation", destination: URL(string: "https://github.com/zheltukheen/lanfi#readme")!)
            }
            .font(.caption)

            VStack(spacing: DesignToken.Spacing.hairline) {
                Text("© 2025–2026 zheltukheen and LanFi contributors")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Text("Ad-hoc signed build · notarization requires an Apple Developer account")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(DesignToken.Spacing.section)
        .frame(width: 430, height: 520)
        .background(Color(nsColor: .windowBackgroundColor))
    }

    private func aboutRow(_ icon: String, _ text: String) -> some View {
        HStack(spacing: DesignToken.Spacing.small) {
            Image(systemName: icon)
                .foregroundColor(.accentColor)
                .frame(width: DesignToken.Layout.rowIconSlot)
            Text(text).font(.caption)
        }
    }
}
