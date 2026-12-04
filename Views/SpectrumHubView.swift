import SwiftUI

/// The Spectrum Hub: every spectrum source LanFi knows about, what it needs and
/// whether it is usable right now.
///
/// It replaces hunting through the Source menu: a live RF Explorer sweep, a
/// Zigbee adapter probe, Wi-Spy detection, a remote sensor URL and a CSV trace
/// are listed together with the reason a source is unavailable.
struct SpectrumHubView: View {
    var onConnect: (String) -> Void
    var onImportCSV: () -> Void
    var onRemoteSource: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var rfExplorerPorts = SerialPortConnection.availablePorts()
    @State private var wispyNames = WispyDetector.connectedDevices().map(\.productName)
    @State private var zigbeeAdapters: [ZigbeeAdapter] = []
    @State private var isProbing = false

    private var sources: [SpectrumSourceDescriptor] {
        SpectrumHub.sources(
            rfExplorerPorts: rfExplorerPorts,
            wispyNames: wispyNames,
            zigbeeAdapters: zigbeeAdapters
        )
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
                    Text("Sources")
                        .font(.caption.weight(.semibold))
                        .foregroundColor(.secondary)
                    ForEach(sources) { source in
                        card(for: source)
                    }
                }
                .padding(DesignToken.Spacing.medium)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(minWidth: 560, idealWidth: 620, minHeight: 440, idealHeight: 540)
    }

    private var header: some View {
        HStack(spacing: DesignToken.Spacing.small) {
            Label("Spectrum Hub", systemImage: "waveform.path.ecg")
                .font(.headline)
            Spacer()
            Button("Refresh") { refresh() }
                .controlSize(.small)
            Button("Close") { dismiss() }
                .controlSize(.small)
                .keyboardShortcut(.cancelAction)
        }
        .padding(DesignToken.Spacing.compact)
        .background(Material.bar)
    }

    private func refresh() {
        rfExplorerPorts = SerialPortConnection.availablePorts()
        wispyNames = WispyDetector.connectedDevices().map(\.productName)
    }

    // MARK: - Cards

    @ViewBuilder
    private func card(for source: SpectrumSourceDescriptor) -> some View {
        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
            // The icon repeats the title, so VoiceOver gets the words once.
            Image(systemName: icon(for: source.kind))
                .frame(width: 20)
                .foregroundColor(source.isReady ? .accentColor : .secondary)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                Text(title(for: source.kind))
                    .font(.subheadline.weight(.semibold))
                Text(detail(for: source))
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if source.kind == .zigbee {
                    Text(
                        "LanFi reads the adapter's stack version only; frame capture needs sniffer firmware it does not flash."
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            // One stop per source: name, state and the reason it is unusable
            // read as a sentence instead of three fragments.
            .accessibilityElement(children: .combine)
            .accessibilityValue(source.isReady ? String(localized: "Ready") : String(localized: "Unavailable"))
            Spacer(minLength: DesignToken.Spacing.small)
            action(for: source)
                .controlSize(.small)
        }
        .padding(DesignToken.Spacing.compact)
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCardSurface()
    }

    @ViewBuilder
    private func action(for source: SpectrumSourceDescriptor) -> some View {
        switch source.kind {
        case .rfExplorer:
            if !rfExplorerPorts.isEmpty {
                Menu("Live sweep") {
                    ForEach(rfExplorerPorts, id: \.self) { port in
                        Button(String(localized: "Live sweep on \(port)")) {
                            onConnect(port)
                            dismiss()
                        }
                    }
                }
                .fixedSize()
            }
        case .wispy, .csvTrace:
            Button("Import CSV Trace…") {
                dismiss()
                onImportCSV()
            }
        case .zigbee:
            Button(isProbing ? String(localized: "Probing…") : String(localized: "Probe serial ports")) {
                probeZigbee()
            }
            .disabled(isProbing)
        case .remoteSensor:
            Button("Remote WLAN Pi / NetAlly URL…") {
                dismiss()
                onRemoteSource()
            }
        }
    }

    private func probeZigbee() {
        isProbing = true
        let ports = ZigbeeAdapterProbe.serialPorts()
        Task {
            let found = await Task.detached(priority: .userInitiated) {
                ZigbeeAdapterProbe.probe(ports)
            }.value
            zigbeeAdapters = found
            isProbing = false
        }
    }

    // MARK: - Wording

    private func icon(for kind: SpectrumSourceKind) -> String {
        switch kind {
        case .rfExplorer: return "antenna.radiowaves.left.and.right"
        case .wispy: return "waveform.path"
        case .zigbee: return "point.3.connected.trianglepath.dotted"
        case .remoteSensor: return "network"
        case .csvTrace: return "tablecells"
        }
    }

    private func title(for kind: SpectrumSourceKind) -> String {
        switch kind {
        case .rfExplorer: return "RF Explorer"
        case .wispy: return "Wi-Spy"
        case .zigbee: return String(localized: "Zigbee (802.15.4)")
        case .remoteSensor: return String(localized: "Remote sensor — WLAN Pi / NetAlly")
        case .csvTrace: return String(localized: "CSV trace from any analyser")
        }
    }

    private func detail(for source: SpectrumSourceDescriptor) -> String {
        switch source.state {
        case .live(let ports):
            return ports.joined(separator: ", ")
        case .detected(let names):
            return String(
                localized:
                    "Wi-Spy detected: \(names.joined(separator: ", ")). Live USB reading needs a driver LanFi does not ship; import a Chanalyzer CSV trace."
            )
        case .adapter(let adapter):
            return String(
                localized: "Zigbee adapter on \(adapter.name) · Z-Stack \(adapter.stackVersion)")
        case .importOnly:
            switch source.kind {
            case .remoteSensor:
                return String(
                    localized:
                        "Reads a spectrum CSV or JSON trace from a WLAN Pi or a NetAlly handheld over a URL."
                )
            default:
                return String(
                    localized:
                        "Imports a recorded sweep from any analyser, including a Chanalyzer export.")
            }
        case .absent:
            switch source.kind {
            case .rfExplorer:
                return String(localized: "No RF Explorer serial port. Connect it, then refresh.")
            case .wispy:
                return String(
                    localized:
                        "No Wi-Spy detected. Connect one over USB, or import a Chanalyzer CSV trace.")
            case .zigbee:
                return String(
                    localized:
                        "No Z-Stack adapter answered. Connect a CC2652 or CC2531 running ZNP firmware over USB."
                )
            default:
                return ""
            }
        }
    }
}
