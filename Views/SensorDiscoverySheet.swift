import SwiftUI

/// G3b: lists SSH-capable hosts found on the local network and hands the chosen
/// one back to the sensor editor. It fills fields, it does not save: a sensor is
/// still added (or corrected) by hand, and the plus button works as before.
struct SensorDiscoverySheet: View {
    let onPick: (DiscoveredSensor) -> Void
    @Environment(\.dismiss) private var dismiss

    @State private var found: [DiscoveredSensor] = []
    @State private var isSearching = false
    @State private var hasSearched = false

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
            AppSheetHeader(
                icon: "antenna.radiowaves.left.and.right",
                title: "Sensors on the LAN",
                subtitle:
                    "Find SSH-capable hosts and fill the editor; nothing is saved until you confirm."
            ) {
                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }

            Divider()

            if isSearching {
                HStack(spacing: DesignToken.Spacing.small) {
                    ProgressView().controlSize(.small)
                    Text("Searching the local network…")
                        .font(.callout)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else if found.isEmpty {
                Text(
                    "No SSH host answered. Check Local Network access, or add the sensor by hand."
                )
                .font(.callout)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else {
                List(found) { sensor in
                    HStack(alignment: .firstTextBaseline, spacing: DesignToken.Spacing.small) {
                        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                            Text(sensor.name).font(.callout.bold())
                            Text("\(sensor.host):\(sensor.port) · \(sensor.detail)")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        Button("Use") {
                            onPick(sensor)
                            dismiss()
                        }
                        .buttonStyle(.borderedProminent)
                        .controlSize(.small)
                    }
                    .padding(.vertical, DesignToken.Spacing.hairline)
                }
                .listStyle(.inset)
            }

            HStack {
                Button {
                    Task { await search() }
                } label: {
                    Label("Search again", systemImage: "arrow.clockwise")
                }
                .disabled(isSearching)
                Spacer()
            }
        }
        .appSheet(width: DesignToken.Layout.sheetWidth, minHeight: 360)
        .task {
            guard !hasSearched else { return }
            await search()
        }
    }

    private func search() async {
        isSearching = true
        hasSearched = true
        found = await SensorDiscoveryService.discover()
        isSearching = false
    }
}
