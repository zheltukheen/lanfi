import SwiftUI

struct RemoteCaptureSheet: View {
    let sensor: RemoteSensor
    @Environment(\.dismiss) private var dismiss
    @State private var interfaceName = "en0"
    @State private var duration = 20
    @State private var monitorMode = true
    @State private var filter = ""
    @State private var isCapturing = false
    @State private var errorMessage: String?
    @State private var savedURL: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
            Text("Remote capture · \(sensor.name)").font(Theme.Typography.cardTitle)
            Text("Runs tcpdump on the remote Mac over SSH. Requires key-based login and passwordless sudo for tcpdump.")
                .font(.caption)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Form {
                TextField("Interface", text: $interfaceName)
                Picker("Duration", selection: $duration) {
                    Text("10 seconds").tag(10)
                    Text("20 seconds").tag(20)
                    Text("30 seconds").tag(30)
                    Text("60 seconds").tag(60)
                }
                Toggle("Monitor mode / radiotap", isOn: $monitorMode)
                TextField("BPF filter", text: $filter)
            }
            .formStyle(.grouped)
            if let errorMessage {
                Text(errorMessage).font(.caption).foregroundColor(AppPalette.danger).textSelection(.enabled)
            }
            if let savedURL {
                Label("Saved \(savedURL.lastPathComponent)", systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundColor(AppPalette.ok)
                AppButton("Reveal", tone: .secondary) {
                    NSWorkspace.shared.activateFileViewerSelecting([savedURL])
                }
            }
            HStack {
                Spacer()
                AppButton("Cancel", tone: .secondary) { dismiss() }
                AppButton("Start Capture", tone: .primary, isBusy: isCapturing) { start() }
            }
        }
        .appSheet(width: DesignToken.Layout.sheetWidthCompact)
    }

    private func start() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "LanFi-Remote.pcap"
        panel.allowedContentTypes = [.data]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        isCapturing = true
        errorMessage = nil
        savedURL = nil
        Task {
            do {
                try await RemoteCaptureService.capture(
                    RemoteCaptureRequest(
                        sensor: sensor, interfaceName: interfaceName,
                        duration: duration, monitorMode: monitorMode, filter: filter
                    ),
                    localURL: url
                )
                await MainActor.run {
                    isCapturing = false
                    savedURL = url
                }
            } catch {
                await MainActor.run {
                    isCapturing = false
                    errorMessage = String(
                        format: String(localized: "Remote capture failed: %@"),
                        error.localizedDescription)
                }
            }
        }
    }
}
