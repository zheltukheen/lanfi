import LanFiCore
import SwiftUI

struct LiveCaptureView: View {
    @ObservedObject var viewModel: AnalyzerViewModel
    var embedded = false
    @Environment(\.dismiss) private var dismiss
    @State private var interfaces: [String] = []
    @State private var selectedInterface = "en0"
    @State private var duration = 20
    @State private var startDelay = 0
    @State private var monitorMode = true
    @State private var outputURL = LiveCaptureView.defaultOutputURL()
    @State private var isCapturing = false
    @State private var errorMessage: String?
    @State private var completedURL: URL?
    @State private var showingAnalysis = false
    @State private var customOutput = false
    @State private var activeCaptureURL: URL?
    @State private var filter = ""
    @State private var profiles: [CaptureProfile] = []
    @State private var channelText = ""
    @State private var selectedBands: Set<WiFiBand> = []
    @State private var triggerMode = 0
    @State private var triggerBSSID = ""
    @State private var waitingForTrigger = false
    @StateObject private var liveCounter = LiveCaptureCounterModel()
    @State private var autoOpenWireshark = UserDefaults.standard.bool(
        forKey: AppSettingsKey.captureAutoWireshark.rawValue)
    @State private var maxFileSizeMB: Int?
    @State private var maxFileCount: Int?
    @State private var rotationSeconds: Int?
    @State private var sliceDataFrameBytes: Int?
    @State private var dwellMilliseconds = 150
    @State private var sixGHzPreferredOnly = false
    @State private var streamToWireshark = false

    var body: some View {
        Group {
            if embedded {
                // The bottom panel is shorter than the form: scroll the fields
                // and keep Start Capture pinned so it is always reachable.
                VStack(spacing: 0) {
                    ScrollView { content.disabled(isCapturing || waitingForTrigger) }
                    footer
                }
            } else {
                VStack(spacing: 0) {
                    content.disabled(isCapturing || waitingForTrigger)
                    footer
                }
            }
        }
        .frame(width: embedded ? nil : 590)
        .sheet(isPresented: $showingAnalysis) {
            OfflineCaptureView(initialURL: completedURL, monitor: viewModel.monitor)
        }
        .onAppear {
            interfaces = LiveCaptureService.interfaceNames()
            if !interfaces.contains(selectedInterface), let first = interfaces.first {
                selectedInterface = first
            }
            monitorMode = selectedInterface == "en0"
            profiles = CaptureProfileStore().load()
        }
        .onChange(of: viewModel.networks.map(\.bssid)) { _ in
            checkTrigger()
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
            HStack {
                // The panel tabs already label this screen; keep the form compact.
                if !embedded {
                    VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                        Text("Live packet capture")
                            .font(Theme.Typography.heading)
                        Text("Writes a standard pcap using macOS tcpdump and BPF.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                Spacer()
                Menu("Profiles") {
                    ForEach(profiles) { profile in
                        Button(profile.name) { apply(profile) }
                    }
                    if !profiles.isEmpty { Divider() }
                    Button("Save current…") { saveProfile() }
                }
                .appMenuStyle()
                .frame(width: 90)
                if !embedded {
                    Button("Close") { dismiss() }
                }
            }

            Divider()

            Grid(
                alignment: .leading, horizontalSpacing: DesignToken.Spacing.card,
                verticalSpacing: DesignToken.Spacing.compact
            ) {
                GridRow {
                    Text("Interface").foregroundColor(.secondary)
                    Picker("", selection: $selectedInterface) {
                        ForEach(interfaces, id: \.self) { name in
                            Text(name).tag(name)
                        }
                    }
                    .labelsHidden()
                    .frame(width: DesignToken.Layout.controlWidthWide)
                }
                GridRow {
                    Text("Channels").foregroundColor(.secondary)
                    VStack(alignment: .leading, spacing: DesignToken.Spacing.micro) {
                        HStack(spacing: DesignToken.Spacing.micro) {
                            ForEach([WiFiBand.band24, WiFiBand.band5, WiFiBand.band6], id: \.self) { band in
                                AppButton(
                                    localized: band.label,
                                    tone: selectedBands.contains(band) ? .primary : .secondary
                                ) { toggle(band) }
                                .help("Add this band's channels to the list")
                            }
                        }
                        TextField("All channels, or e.g. 1,6,11", text: $channelText)
                            .textFieldStyle(.roundedBorder)
                            .frame(minWidth: 180, maxWidth: 280)
                        Text(
                            "Monitor mode hops across channels. One channel pins the interface; a longer list is tuned by LanFi while it captures, staying on each channel for the dwell below."
                        )
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .frame(minWidth: 220, maxWidth: 340, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                        Toggle("6 GHz: preferred scanning channels only", isOn: $sixGHzPreferredOnly)
                            .toggleStyle(.checkbox)
                            .font(.caption)
                            .disabled(!selectedBands.contains(.band6))
                            .onChange(of: sixGHzPreferredOnly) { _ in rebuildChannels() }
                        if CaptureProfile.parseChannels(channelText).count > 1 {
                            HStack(spacing: DesignToken.Spacing.small) {
                                Text("Hop every")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                Picker("", selection: $dwellMilliseconds) {
                                    ForEach(CaptureChannelPlan.dwellChoices, id: \.self) { value in
                                        Text("\(value) ms").tag(value)
                                    }
                                }
                                .labelsHidden()
                                .frame(width: DesignToken.Layout.controlWidthSmall)
                            }
                        }
                    }
                }
                GridRow {
                    Text("Duration").foregroundColor(.secondary)
                    Picker("", selection: $duration) {
                        Text("10 seconds").tag(10)
                        Text("20 seconds").tag(20)
                        Text("30 seconds").tag(30)
                        Text("60 seconds").tag(60)
                        Text("2 minutes").tag(120)
                        Text("5 minutes").tag(300)
                    }
                    .labelsHidden()
                    .frame(width: DesignToken.Layout.controlWidthWide)
                }
                GridRow {
                    Text("File size").foregroundColor(.secondary)
                    VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                        Picker("", selection: $maxFileSizeMB) {
                            Text("Single file").tag(Int?.none)
                            ForEach(CaptureLimits.sizeChoices, id: \.self) { size in
                                Text("\(size) MB per file").tag(Int?.some(size))
                            }
                        }
                        .labelsHidden()
                        .frame(width: DesignToken.Layout.controlWidthWide)
                        .disabled(streamToWireshark)
                        Text(
                            streamToWireshark
                                ? "A live stream reads one file, so the size cap is off while Wireshark is watching."
                                : "tcpdump rotates the file at this size; LanFi merges the parts back into one capture."
                        )
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .frame(minWidth: 220, maxWidth: 340, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                GridRow {
                    Text("Rotate every").foregroundColor(.secondary)
                    VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                        Picker("", selection: $rotationSeconds) {
                            Text("No time rotation").tag(Int?.none)
                            ForEach(CaptureLimits.rotationChoices, id: \.self) { seconds in
                                Text(
                                    seconds % 60 == 0
                                        ? "Every \(seconds / 60) min" : "Every \(seconds) s"
                                )
                                .tag(Int?.some(seconds))
                            }
                        }
                        .labelsHidden()
                        .frame(width: DesignToken.Layout.controlWidthWide)
                        .disabled(streamToWireshark)
                        Text(
                            "Starts a new part on that interval; LanFi merges the parts back into one capture, so the time bound survives a long run."
                        )
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .frame(minWidth: 220, maxWidth: 340, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                GridRow {
                    Text("File count").foregroundColor(.secondary)
                    VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                        Picker("", selection: $maxFileCount) {
                            Text("Keep every part").tag(Int?.none)
                            ForEach(CaptureLimits.fileCountChoices, id: \.self) { count in
                                Text("Ring of \(count) files").tag(Int?.some(count))
                            }
                        }
                        .labelsHidden()
                        .frame(width: DesignToken.Layout.controlWidthWide)
                        .disabled(rotationSeconds != nil || maxFileSizeMB == nil || streamToWireshark)
                        Text(
                            rotationSeconds != nil
                                ? "A time-rotated capture keeps every part: tcpdump ignores the file count once the interval rotates."
                                : "With a ring, tcpdump overwrites the oldest part instead of filling the disk. LanFi reorders the ring back into capture order on merge."
                        )
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .frame(minWidth: 220, maxWidth: 340, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                GridRow {
                    Text("Data frames").foregroundColor(.secondary)
                    VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                        Picker("", selection: $sliceDataFrameBytes) {
                            Text("Keep full frames").tag(Int?.none)
                            ForEach(CaptureLimits.sliceChoices, id: \.self) { size in
                                Text("≤ \(size) bytes").tag(Int?.some(size))
                            }
                        }
                        .labelsHidden()
                        .frame(width: DesignToken.Layout.controlWidthWide)
                        Text(
                            "Truncates data-frame payloads after the capture; management and control frames stay whole, so IE decoding is unaffected."
                        )
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .frame(minWidth: 220, maxWidth: 340, alignment: .leading)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                GridRow {
                    Text("Trigger").foregroundColor(.secondary)
                    Picker("", selection: $triggerMode) {
                        Text("Start immediately").tag(0)
                        Text("After start delay").tag(1)
                        Text("When BSSID appears").tag(2)
                    }
                    .labelsHidden()
                    .frame(width: 300)
                }
                if triggerMode == 2 {
                    GridRow {
                        Text("Target BSSID").foregroundColor(.secondary)
                        TextField("AA:BB:CC:DD:EE:FF", text: $triggerBSSID)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 300)
                    }
                }
                GridRow {
                    Text("Start delay").foregroundColor(.secondary)
                    Picker("", selection: $startDelay) {
                        Text("No delay").tag(0)
                        Text("5 seconds").tag(5)
                        Text("10 seconds").tag(10)
                        Text("30 seconds").tag(30)
                    }
                    .labelsHidden()
                    .frame(width: DesignToken.Layout.controlWidthWide)
                }
                GridRow {
                    Text("BPF filter").foregroundColor(.secondary)
                    TextField("e.g. type mgt subtype beacon", text: $filter)
                        .textFieldStyle(.roundedBorder)
                        .frame(minWidth: 220, maxWidth: 340)
                }
                GridRow {
                    Text("Output").foregroundColor(.secondary)
                    HStack {
                        Text(outputURL.path)
                            .font(.caption2)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .frame(maxWidth: 360, alignment: .leading)
                        Button("Choose…") { chooseOutput() }
                            .controlSize(.small)
                    }
                }
            }

            Toggle("Stream into Wireshark while capturing", isOn: $streamToWireshark)
                .disabled(!WiresharkLiveStream.isAvailable)
            if !WiresharkLiveStream.isAvailable {
                Text("Install Wireshark to watch frames live; the capture still writes a file.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            } else if streamToWireshark {
                Text(
                    "Wireshark opens a live capture that follows the file as tcpdump writes it. No packet data leaves this Mac."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }

            Toggle("Open capture in Wireshark when finished", isOn: $autoOpenWireshark)
                .onChange(of: autoOpenWireshark) { value in
                    UserDefaults.standard.set(value, forKey: AppSettingsKey.captureAutoWireshark.rawValue)
                }

            Toggle("Monitor mode / radiotap (Wi-Fi interfaces)", isOn: $monitorMode)
                .disabled(!selectedInterface.hasPrefix("en"))
                .help("Adds -I -y IEEE802_11_RADIO. Disable if the driver rejects monitor mode.")

            Text(
                "macOS requires administrator authorization for BPF. LanFi does not install a privileged helper or store credentials. Built-in Apple Wi-Fi adapters often expose monitor mode but deliver zero frames; use an external monitor-capable adapter, or use Data → Export PCAP (Synthetic Beacons) for offline analysis."
            )
            .font(.caption2)
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundColor(AppPalette.danger)
                    .textSelection(.enabled)
            }
            if completedURL != nil {
                HStack(spacing: DesignToken.Spacing.micro) {
                    Image(systemName: "checkmark.circle.fill").foregroundColor(AppPalette.ok)
                    Text("Saved \(savedURL.lastPathComponent)")
                        .font(.caption)
                    Button("Analyze capture") {
                        showingAnalysis = true
                    }
                    .controlSize(.small)
                    Button("Reveal in Finder") {
                        NSWorkspace.shared.activateFileViewerSelecting([savedURL])
                    }
                    .controlSize(.small)
                    Button("Open in Wireshark") {
                        openInWireshark()
                    }
                    .controlSize(.small)
                    Button("New capture") {
                        outputURL = Self.defaultOutputURL()
                        completedURL = nil
                        customOutput = false
                    }
                    .controlSize(.small)
                }
            }

        }
        .padding(embedded ? DesignToken.Spacing.compact : DesignToken.Layout.contentPadding)
    }

    private var footer: some View {
        VStack(spacing: 0) {
            Divider()
            HStack {
                if isCapturing || !liveCounter.snapshot.isEmpty {
                    liveThreatStrip
                }
                Spacer()
                if isCapturing {
                    ProgressView().controlSize(.small)
                    Text("Capturing… authorize the macOS prompt.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    AppButton("Stop", tone: .secondary) {
                        LiveCaptureService.requestStop(for: activeCaptureURL ?? outputURL)
                    }
                }
                if waitingForTrigger {
                    AppButton("Cancel trigger", tone: .secondary) { waitingForTrigger = false }
                    Text("Waiting for \(triggerBSSID)…").font(.caption).foregroundColor(.secondary)
                } else {
                    AppButton(
                        "Start Capture", tone: .primary, isBusy: isCapturing,
                        isEnabled: !(isCapturing || interfaces.isEmpty)
                    ) { armOrStart() }
                }
            }
            .padding(.horizontal, embedded ? DesignToken.Spacing.compact : DesignToken.Layout.contentPadding)
            .padding(.vertical, DesignToken.Spacing.small)
        }
    }

    /// P2: counters while tcpdump is still writing, not after the capture ends.
    private var liveThreatStrip: some View {
        let snapshot = liveCounter.snapshot
        return HStack(spacing: DesignToken.Spacing.medium) {
            Label("\(snapshot.deauth)", systemImage: "bolt.slash")
                .help("Deauthentication frames")
            Label("\(snapshot.disassoc)", systemImage: "wifi.slash")
                .help("Disassociation frames")
            Label("\(snapshot.eapolKeyFrames)", systemImage: "key")
                .help("EAPOL-Key frames")
            if snapshot.completeHandshakes > 0 {
                Label("\(snapshot.completeHandshakes)", systemImage: "exclamationmark.triangle")
                    .foregroundColor(AppPalette.warning)
                    .help("Complete EAPOL handshakes")
            }
            Text("live")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .font(.caption.monospacedDigit())
    }

    private func openInWireshark() {
        guard completedURL != nil else { return }
        let app = URL(fileURLWithPath: "/Applications/Wireshark.app")
        if FileManager.default.fileExists(atPath: app.path) {
            NSWorkspace.shared.open(
                [savedURL],
                withApplicationAt: app,
                configuration: NSWorkspace.OpenConfiguration()
            )
        } else {
            NSWorkspace.shared.open(savedURL)
        }
    }

    private var savedURL: URL {
        completedURL ?? URL(fileURLWithPath: "")
    }

    private func armOrStart() {
        if triggerMode == 2 {
            let target = triggerBSSID.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            guard !target.isEmpty else {
                errorMessage = String(localized: "Enter a target BSSID.")
                return
            }
            if viewModel.networks.contains(where: { $0.bssid.uppercased() == target }) {
                start()
            } else {
                waitingForTrigger = true
                errorMessage = nil
            }
        } else {
            start()
        }
    }

    private func checkTrigger() {
        guard waitingForTrigger else { return }
        let target = triggerBSSID.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard viewModel.networks.contains(where: { $0.bssid.uppercased() == target }) else { return }
        waitingForTrigger = false
        start()
    }

    private func start() {
        errorMessage = nil
        completedURL = nil
        if !customOutput { outputURL = Self.defaultOutputURL() }
        let channels = CaptureProfile.parseChannels(channelText)
        let refs = channels.map { number -> CaptureChannelRef in
            let match = viewModel.supportedChannels.first { channel in
                channel.channel == number
                    && (selectedBands.isEmpty || selectedBands.contains(channel.band))
            }
            return CaptureChannelRef(band: match?.band, channel: number)
        }
        let plan: CaptureChannelPlan? =
            refs.count > 1
            ? CaptureChannelPlan(channels: refs, dwellMilliseconds: dwellMilliseconds) : nil
        let limits = CaptureLimits(
            maxFileSizeMB: streamToWireshark ? nil : maxFileSizeMB,
            maxFileCount: streamToWireshark ? nil : maxFileCount,
            rotationSeconds: streamToWireshark ? nil : rotationSeconds,
            sliceDataFrameBytes: sliceDataFrameBytes)
        let options = LiveCaptureOptions(
            interfaceName: selectedInterface,
            duration: duration,
            outputURL: outputURL,
            monitorMode: monitorMode && selectedInterface.hasPrefix("en"),
            filter: filter,
            startDelay: startDelay,
            channel: pinnedChannel,
            channelPlan: plan,
            limits: limits,
            streamToWireshark: streamToWireshark && WiresharkLiveStream.isAvailable
        )
        isCapturing = true
        activeCaptureURL = outputURL
        liveCounter.start(url: outputURL)
        Task {
            do {
                let result = try await Task.detached(priority: .userInitiated) {
                    try await LiveCaptureService.capture(options)
                }.value
                await MainActor.run {
                    liveCounter.stop()
                    isCapturing = false
                    activeCaptureURL = nil
                    completedURL = result
                    if autoOpenWireshark { openInWireshark() }
                }
            } catch {
                await MainActor.run {
                    liveCounter.stop()
                    isCapturing = false
                    activeCaptureURL = nil
                    errorMessage = String(
                        format: String(localized: "Capture failed: %@"),
                        error.localizedDescription)
                }
            }
        }
    }

    /// A capture can pin one channel; a longer list stays in the profile.
    private var pinnedChannel: Int? {
        let channels = CaptureProfile.parseChannels(channelText)
        return channels.count == 1 ? channels.first : nil
    }

    private func toggle(_ band: WiFiBand) {
        if selectedBands.contains(band) {
            selectedBands.remove(band)
        } else {
            selectedBands.insert(band)
        }
        rebuildChannels()
    }

    private func rebuildChannels() {
        guard !selectedBands.isEmpty else { return }
        channelText = CaptureProfile.channels(
            for: selectedBands, available: viewModel.supportedChannels,
            pscOnly: sixGHzPreferredOnly
        )
        .map(String.init)
        .joined(separator: ",")
    }

    private func apply(_ profile: CaptureProfile) {
        selectedInterface = profile.interfaceName
        duration = profile.duration
        monitorMode = profile.monitorMode
        filter = profile.filter
        channelText = (profile.channels ?? profile.channel.map { [$0] } ?? []).map(String.init)
            .joined(separator: ",")
        maxFileSizeMB = profile.limits?.maxFileSizeMB
        maxFileCount = profile.limits?.maxFileCount
        sliceDataFrameBytes = profile.limits?.sliceDataFrameBytes
        dwellMilliseconds = profile.dwellMilliseconds ?? 150
        sixGHzPreferredOnly = profile.sixGHzPreferredOnly ?? false
        selectedBands = []
    }

    private func saveProfile() {
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 22))
        field.stringValue = "Capture profile"
        let alert = NSAlert()
        alert.messageText = String(localized: "Save capture profile")
        alert.accessoryView = field
        alert.addButton(withTitle: String(localized: "Save"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let profile = CaptureProfile.new(
            name: name, interfaceName: selectedInterface, duration: duration,
            monitorMode: monitorMode, filter: filter,
            channel: pinnedChannel, channels: CaptureProfile.parseChannels(channelText),
            limits: CaptureLimits(
                maxFileSizeMB: maxFileSizeMB, maxFileCount: maxFileCount,
                sliceDataFrameBytes: sliceDataFrameBytes),
            dwellMilliseconds: dwellMilliseconds,
            sixGHzPreferredOnly: sixGHzPreferredOnly
        )
        if let index = profiles.firstIndex(where: { $0.name == name }) {
            profiles[index] = profile
        } else {
            profiles.append(profile)
        }
        CaptureProfileStore().save(profiles)
    }

    private func chooseOutput() {
        let panel = NSSavePanel()
        panel.title = String(localized: "Save packet capture")
        panel.nameFieldStringValue = outputURL.lastPathComponent
        panel.allowedContentTypes = [.init(filenameExtension: "pcap") ?? .data]
        if panel.runModal() == .OK, let url = panel.url {
            outputURL = url
            customOutput = true
        }
    }

    private static func defaultOutputURL() -> URL {
        let folder =
            FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let stamp = Date().formatted(.iso8601.year().month().day().time(includingFractionalSeconds: true))
            .replacingOccurrences(of: ":", with: "-")
            .replacingOccurrences(of: ".", with: "-")
        let suffix = UUID().uuidString.prefix(6)
        return folder.appendingPathComponent("LanFi-\(stamp)-\(suffix).pcap")
    }
}
