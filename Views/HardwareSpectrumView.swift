import Accessibility
import SwiftUI
import AppKit
import Combine
import UniformTypeIdentifiers
import LanFiCore

/// Live hardware-spectrum window: RF Explorer over USB-serial, Wi-Spy
/// device status, and CSV trace import (Chanalyzer exports and generic
/// frequency/dBm tables).
struct HardwareSpectrumView: View {
    var embedded = false
    @StateObject private var controller = HardwareSpectrumController.shared
    @Environment(\.colorScheme) private var colorScheme
    @State private var selectedPort: String?
    @State private var statusText = WispyDetector.statusText
    @State private var importError: String?
    @State private var showingRemoteSource = false
    @State private var remoteURL = ""
    @State private var remoteError: String?
    @State private var remoteLoading = false
    @State private var replayIndex = 0.0
    @State private var isReplaying = false
    @State private var replayActive = false
    @State private var replayClock = Date()
    @State private var recordingError: String?
    @State private var showingHub = false

    private let replayTicker = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()

    private let plotInsets = EdgeInsets(top: 24, leading: 56, bottom: 26, trailing: 16)
    private let amplitudeRange: ClosedRange<Double> = -110...(-20)

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if let sweep = displayedSweep {
                VStack(spacing: 0) {
                    chart(sweep: sweep)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .padding(DesignToken.Spacing.small)
                    if replayActive, let recording = controller.recording {
                        replayBar(recording)
                    }
                    interfererStrip(sweep: sweep)
                }
            } else {
                emptyState
            }
        }
        .onReceive(replayTicker) { now in
            advanceReplay(to: now)
        }
        .frame(minWidth: embedded ? 0 : 900, minHeight: embedded ? 0 : 520)
        .sheet(isPresented: $showingRemoteSource) { remoteSourceSheet }
        .sheet(isPresented: $showingHub) {
            SpectrumHubView(
                onConnect: { port in
                    selectedPort = port
                    controller.connect(portPath: port)
                },
                onImportCSV: { importCSV() },
                onRemoteSource: { showingRemoteSource = true })
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: DesignToken.Spacing.medium) {
            Button {
                showingHub = true
            } label: {
                Label("Spectrum Hub", systemImage: "waveform.path.ecg")
                    .font(.caption)
            }
            .controlSize(.small)
            .help("Every spectrum source LanFi can read, and what each one needs")

            Menu {
                let ports = controller.availablePorts
                if ports.isEmpty {
                    Text("No serial ports found")
                } else {
                    ForEach(ports, id: \.self) { port in
                        Button("RF Explorer — \(port)") {
                            selectedPort = port
                            controller.connect(portPath: port)
                        }
                    }
                }
                Divider()
                Button("Wi-Spy status: refresh") {
                    statusText = WispyDetector.statusText
                }
                Divider()
                Button("Remote WLAN Pi / NetAlly URL…") { showingRemoteSource = true }
                Button("Import CSV Trace…") { importCSV() }
            } label: {
                Label("Source", systemImage: "cable.connector")
                    .font(.caption)
            }
            .appMenuStyle()

            if controller.isConnected || controller.state == .connecting {
                Button(controller.isConnected ? "Disconnect" : "Connecting…") {
                    controller.disconnect()
                }
                .disabled(!controller.isConnected)
                .controlSize(.small)
            } else if let port = selectedPort {
                Button("Connect \((port as NSString).lastPathComponent)") {
                    controller.connect(portPath: port)
                }
                .controlSize(.small)
            }

            if !controller.deviceInfo.isEmpty {
                Text(controller.deviceInfo)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            Spacer()

            Toggle("Max Hold", isOn: $controller.useMaxHold)
                .toggleStyle(.checkbox)
                .controlSize(.small)
            Button("Reset") { controller.resetMaxHold() }
                .controlSize(.small)
                .disabled(controller.maxHoldSweep == nil)
            Button(controller.isRecording ? "Stop Recording" : "Record") { toggleRecording() }
                .controlSize(.small)
                .foregroundColor(controller.isRecording ? AppPalette.danger : nil)
            Button("Save Recording…") { saveRecording() }
                .controlSize(.small)
                .disabled(controller.recording?.isEmpty ?? true)
            Button("Open Recording…") { openRecording() }
                .controlSize(.small)
            Button("Export CSV…") { exportCSV() }
                .controlSize(.small)
                .disabled(displayedSweep == nil)
        }
        .padding(DesignToken.Spacing.compact)
        .background(Material.bar)
    }

    // MARK: - Recording replay

    private var displayedSweep: SpectrumSweep? {
        if replayActive, let recording = controller.recording,
            let sweep = recording.sweep(at: Int(replayIndex.rounded()))
        {
            return sweep
        }
        return controller.latestSweep
    }

    private func toggleRecording() {
        replayActive = false
        isReplaying = false
        if controller.isRecording {
            let recording = controller.stopRecording()
            recordingError = nil
            replayIndex = Double(max((recording?.frameCount ?? 1) - 1, 0))
            replayActive = recording?.isEmpty == false
        } else {
            controller.startRecording()
        }
    }

    private func advanceReplay(to now: Date) {
        guard isReplaying, let recording = controller.recording else { return }
        let elapsed = max(now.timeIntervalSince(replayClock), 0)
        replayClock = now
        let last = Double(max(recording.frameCount - 1, 0))
        let next = replayIndex + elapsed / max(recording.cadence, 0.05)
        if next >= last {
            replayIndex = last
            isReplaying = false
        } else {
            replayIndex = next
        }
    }

    private func replayBar(_ recording: SpectrumRecording) -> some View {
        let last = Double(max(recording.frameCount - 1, 0))
        let index = Int(replayIndex.rounded())
        let offset = recording.frame(at: index)?.offset ?? 0
        return HStack(spacing: DesignToken.Spacing.compact) {
            Button {
                if isReplaying {
                    isReplaying = false
                } else {
                    if replayIndex >= last { replayIndex = 0 }
                    replayClock = Date()
                    isReplaying = true
                }
            } label: {
                Image(systemName: isReplaying ? "pause.fill" : "play.fill")
            }
            .buttonStyle(.borderless)
            .help(isReplaying ? "Pause replay" : "Replay at the recorded cadence")

            Slider(
                value: Binding(
                    get: { replayIndex },
                    set: { value in
                        replayIndex = value
                        isReplaying = false
                    }
                ),
                in: 0...max(last, 1),
                step: 1
            )
            .frame(maxWidth: 320)

            Text(String(format: "%.1f s", offset))
                .font(.caption.monospacedDigit())
                .foregroundColor(.secondary)
            Text("\(index + 1)/\(recording.frameCount) · \(String(format: "%.2f s", recording.duration))")
                .font(.caption2.monospacedDigit())
                .foregroundColor(.secondary)
            if let recordingError {
                Text(recordingError).font(.caption2).foregroundColor(AppPalette.danger)
            }
            Spacer()
            Button("Export waterfall…") { exportWaterfall(recording) }
                .controlSize(.small)
                .help("Save the whole recording as one PNG, newest sweep at the top")
            Button("Export aggregate heatmap…") { exportAggregateHeatmap(recording) }
                .controlSize(.small)
                .help("Save where the energy sits across frequency and signal strength")
            Button("Live") {
                isReplaying = false
                replayActive = false
            }
            .controlSize(.small)
        }
        .padding(.horizontal, DesignToken.Spacing.compact)
        .padding(.vertical, DesignToken.Spacing.micro)
        .background(Material.bar)
    }

    private func saveRecording() {
        guard let recording = controller.recording, !recording.isEmpty else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "lanfispectrum") ?? .json]
        panel.nameFieldStringValue = SpectrumRecordingStore.defaultName(for: recording) + ".lanfispectrum"
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try recording.data().write(to: url, options: .atomic)
                recordingError = nil
            } catch {
                recordingError = "Could not write the recording: \(error.localizedDescription)"
            }
        }
    }

    private func exportWaterfall(_ recording: SpectrumRecording) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue =
            SpectrumRecordingStore.defaultName(for: recording) + "-waterfall.png"
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                let data = try SpectrumWaterfallRenderer.pngData(for: recording)
                try data.write(to: url, options: .atomic)
                recordingError = nil
            } catch {
                recordingError =
                    (error as? LocalizedError)?.errorDescription
                    ?? "Could not write the waterfall: \(error.localizedDescription)"
            }
        }
    }

    /// G33: frequency × signal strength, brightness by how often the level was
    /// recorded. The waterfall keeps the time axis; this drops it.
    private func exportAggregateHeatmap(_ recording: SpectrumRecording) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.png]
        panel.nameFieldStringValue =
            SpectrumRecordingStore.defaultName(for: recording) + "-aggregate.png"
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                let data = try SpectrumAggregateHeatmapRenderer.pngData(for: recording)
                try data.write(to: url, options: .atomic)
                recordingError = nil
            } catch {
                recordingError =
                    (error as? LocalizedError)?.errorDescription
                    ?? "Could not write the aggregate heatmap: \(error.localizedDescription)"
            }
        }
    }

    private func openRecording() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "lanfispectrum") ?? .json, .json]
        panel.allowsMultipleSelection = false
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                let recording = try SpectrumRecordingStore.load(url)
                controller.loadRecording(recording)
                replayIndex = 0
                isReplaying = false
                replayActive = true
                recordingError = nil
            } catch {
                recordingError =
                    (error as? LocalizedError)?.errorDescription
                    ?? "Could not read the recording: \(error.localizedDescription)"
            }
        }
    }

    private var emptyState: some View {
        AppEmptyState(
            icon: "waveform.path.ecg",
            title: Text("No hardware spectrum source connected"),
            message: Text(
                controller.availablePorts.isEmpty
                    ? LocalizedStringKey(
                        "RF Explorer: no USB-serial port found. Connect the device — it appears as /dev/cu.usbserial-* — then pick it from the Source menu."
                    )
                    : LocalizedStringKey(
                        "RF Explorer: choose the serial port from the Source menu to start a live sweep."
                    )),
            details: {
                VStack(spacing: DesignToken.Spacing.tight) {
                    Text(statusText)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    if let importError {
                        Text(importError)
                            .font(.caption)
                            .foregroundColor(AppPalette.danger)
                    }
                }
            },
            actions: {
                HStack(spacing: DesignToken.Spacing.small) {
                    AppButton("Import CSV Trace…", tone: .primary) { importCSV() }
                    AppButton("Spectrum Hub") { showingHub = true }
                }
            }
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Interferers

    private func interfererStrip(sweep: SpectrumSweep) -> some View {
        let interferers = SpectrumClassifier.classify(sweep)
        return VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
            HStack(spacing: DesignToken.Spacing.small) {
                Text("Interferer classification")
                    .font(Theme.Typography.captionEmphasis)
                Text("\(sweep.source) · \(sweep.pointCount) points")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Spacer()
            }
            if interferers.isEmpty {
                Text("No lobe rises 6 dB above the sweep median.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            } else {
                HStack(spacing: DesignToken.Spacing.card) {
                    ForEach(interferers.prefix(4)) { interferer in
                        HStack(spacing: DesignToken.Spacing.tight) {
                            Circle()
                                .fill(interferer.confidence == .high ? AppPalette.warning : Color.secondary)
                                .frame(
                                    width: DesignToken.Layout.statusDotSmall, height: DesignToken.Layout.statusDotSmall)
                            Text(interferer.kind.label).font(.caption2)
                            Text(
                                String(
                                    format: "%.0f MHz · %.0f dBm",
                                    interferer.frequencyMHz, interferer.levelDBM)
                            )
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(.secondary)
                        }
                    }
                    Spacer()
                }
            }
            if sweep.startMHz < 2500, sweep.endMHz > 2400 {
                Text(
                    "Zigbee coexistence: quiet 2.4 GHz channels \(ZigbeeCoexistence.quietChannels.map(String.init).joined(separator: ", "))."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal, DesignToken.Spacing.compact)
        .padding(.bottom, DesignToken.Spacing.compact)
    }

    private var remoteSourceSheet: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
            AppSheetHeader(
                icon: "antenna.radiowaves.left.and.right",
                title: "Remote spectrum source",
                subtitle:
                    "WLAN Pi and NetAlly exports both end in a frequency/dBm table. Enter an http(s) URL that serves CSV or {\"startMHz\",\"stepMHz\",\"amplitudes\"} JSON."
            )
            TextField("http://wlanpi.local:8080/sweep.csv", text: $remoteURL)
                .textFieldStyle(.roundedBorder)
            if let remoteError {
                Text(remoteError).font(.caption).foregroundColor(AppPalette.danger)
            }
            HStack {
                Spacer()
                AppButton("Cancel", tone: .secondary) { showingRemoteSource = false }
                AppButton(
                    localized: remoteLoading ? "Fetching…" : "Fetch",
                    tone: .primary, isBusy: remoteLoading,
                    isEnabled: !(remoteLoading || remoteURL.isEmpty)
                ) { fetchRemoteSource() }
            }
        }
        .appSheet(width: DesignToken.Layout.sheetWidthCompact)
    }

    private func fetchRemoteSource() {
        guard let url = URL(string: remoteURL.trimmingCharacters(in: .whitespaces)) else {
            remoteError = RemoteSpectrumSource.FetchError.invalidURL.errorDescription
            return
        }
        remoteLoading = true
        remoteError = nil
        Task {
            do {
                let sweep = try await RemoteSpectrumSource.fetch(url: url)
                await MainActor.run {
                    controller.loadImport(sweep)
                    remoteLoading = false
                    showingRemoteSource = false
                }
            } catch {
                await MainActor.run {
                    remoteError = String(
                        format: String(localized: "Remote fetch failed: %@"), error.localizedDescription)
                    remoteLoading = false
                }
            }
        }
    }

    // MARK: - Chart

    private func chart(sweep: SpectrumSweep) -> some View {
        GeometryReader { geo in
            let plotRect = CGRect(
                x: plotInsets.leading,
                y: plotInsets.top,
                width: max(0, geo.size.width - plotInsets.leading - plotInsets.trailing),
                height: max(0, geo.size.height - plotInsets.top - plotInsets.bottom)
            )
            Canvas { context, _ in
                drawGrid(context: context, plotRect: plotRect)
                drawChannelGuides(context: context, plotRect: plotRect, sweep: sweep)
                if let hold = controller.maxHoldSweep, hold.isSameGrid(as: sweep) {
                    drawTrace(
                        context: context, plotRect: plotRect, sweep: hold,
                        color: AppPalette.warning.opacity(0.8), lineWidth: 1.2
                    )
                }
                drawTrace(
                    context: context, plotRect: plotRect, sweep: sweep,
                    color: .accentColor, lineWidth: 1.6
                )
                if let peak = sweep.peak() {
                    let point = pointFor(mhz: peak.mhz, dbm: peak.dbm, plotRect: plotRect, sweep: sweep)
                    context.fill(
                        Path(ellipseIn: CGRect(x: point.x - 3.5, y: point.y - 3.5, width: 7, height: 7)),
                        with: .color(AppPalette.danger)
                    )
                    context.draw(
                        Text(String(format: "%.1f dBm @ %.3f MHz", peak.dbm, peak.mhz))
                            .font(DesignToken.Typography.sectionLabel)
                            .foregroundColor(AppPalette.danger),
                        at: CGPoint(x: min(point.x + 8, plotRect.maxX - 90), y: max(point.y - 12, plotRect.minY + 8))
                    )
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityChartDescriptor(
                HardwareSpectrumDescriptor(
                    sweep: sweep,
                    maxHold: controller.maxHoldSweep.flatMap {
                        $0.isSameGrid(as: sweep) ? $0 : nil
                    })
            )
            .accessibilityLabel("Hardware spectrum trace")
            .accessibilityValue(
                String(
                    format:
                        String(localized: "%.3f to %.3f MHz, %lld points, peak %.1f dBm"),
                    sweep.startMHz, sweep.endMHz, sweep.pointCount,
                    sweep.peak()?.dbm ?? 0
                )
            )
        }
    }

    private func xFor(mhz: Double, plotRect: CGRect, sweep: SpectrumSweep) -> CGFloat {
        let t = (mhz - sweep.startMHz) / max(sweep.spanMHz, 0.0001)
        return plotRect.minX + CGFloat(min(max(t, 0), 1)) * plotRect.width
    }

    private func yFor(dbm: Double, plotRect: CGRect) -> CGFloat {
        let t = (dbm - amplitudeRange.lowerBound) / (amplitudeRange.upperBound - amplitudeRange.lowerBound)
        return plotRect.maxY - CGFloat(min(max(t, 0), 1)) * plotRect.height
    }

    private func pointFor(mhz: Double, dbm: Double, plotRect: CGRect, sweep: SpectrumSweep) -> CGPoint {
        CGPoint(x: xFor(mhz: mhz, plotRect: plotRect, sweep: sweep), y: yFor(dbm: dbm, plotRect: plotRect))
    }

    private func drawGrid(context: GraphicsContext, plotRect: CGRect) {
        let background = colorScheme == .dark ? Color.black.opacity(0.85) : Theme.Surface.panel
        context.fill(Path(plotRect), with: .color(background))
        for dbm in stride(from: -100.0, through: -30.0, by: 10.0) {
            let y = yFor(dbm: dbm, plotRect: plotRect)
            var line = Path()
            line.move(to: CGPoint(x: plotRect.minX, y: y))
            line.addLine(to: CGPoint(x: plotRect.maxX, y: y))
            context.stroke(line, with: .color(.secondary.opacity(0.18)), lineWidth: Theme.Stroke.hairline)
            context.draw(
                Text("\(Int(dbm))").font(DesignToken.Typography.captionSmall).foregroundColor(.secondary),
                at: CGPoint(x: plotRect.minX - 6, y: y), anchor: .trailing
            )
        }
    }

    private func drawChannelGuides(context: GraphicsContext, plotRect: CGRect, sweep: SpectrumSweep) {
        // 2.4 GHz channels: centre 2412 + 5·(n-1) MHz, 22 MHz wide.
        for channel in 1...13 {
            let center = 2412.0 + 5.0 * Double(channel - 1)
            guard center + 11 > sweep.startMHz, center - 11 < sweep.endMHz else { continue }
            let x1 = xFor(mhz: center - 11, plotRect: plotRect, sweep: sweep)
            let x2 = xFor(mhz: center + 11, plotRect: plotRect, sweep: sweep)
            var band = Path()
            band.move(to: CGPoint(x: x1, y: plotRect.minY))
            band.addLine(to: CGPoint(x: x2, y: plotRect.minY))
            context.stroke(
                band, with: .color(AppPalette.band(.band24).opacity(0.5)),
                style: StrokeStyle(lineWidth: Theme.Stroke.hairline, dash: [3, 3])
            )
            context.draw(
                Text("\(channel)").font(DesignToken.Typography.annotation).foregroundColor(
                    AppPalette.band(.band24).opacity(0.9)),
                at: CGPoint(x: (x1 + x2) / 2, y: plotRect.maxY - 7)
            )
        }
        // 5 GHz channels (U-NII-1/2A/2C/3): standard 20 MHz centres.
        let fiveGHz: [(Int, Double)] = [
            (36, 5180), (40, 5200), (44, 5220), (48, 5240),
            (52, 5260), (56, 5280), (60, 5300), (64, 5320),
            (100, 5500), (104, 5520), (108, 5540), (112, 5560), (116, 5580),
            (120, 5600), (124, 5620), (128, 5640), (132, 5660), (136, 5680), (140, 5700),
            (149, 5745), (153, 5765), (157, 5785), (161, 5805), (165, 5805 + 20),
        ]
        for (channel, center) in fiveGHz {
            guard center + 10 > sweep.startMHz, center - 10 < sweep.endMHz else { continue }
            let x1 = xFor(mhz: center - 10, plotRect: plotRect, sweep: sweep)
            let x2 = xFor(mhz: center + 10, plotRect: plotRect, sweep: sweep)
            var band = Path()
            band.move(to: CGPoint(x: x1, y: plotRect.minY))
            band.addLine(to: CGPoint(x: x2, y: plotRect.minY))
            context.stroke(
                band, with: .color(AppPalette.band(.band5).opacity(0.5)),
                style: StrokeStyle(lineWidth: Theme.Stroke.hairline, dash: [3, 3])
            )
            context.draw(
                Text("\(channel)").font(DesignToken.Typography.annotation).foregroundColor(
                    AppPalette.band(.band5).opacity(0.9)),
                at: CGPoint(x: (x1 + x2) / 2, y: plotRect.minY + 7)
            )
        }
    }

    private func drawTrace(
        context: GraphicsContext, plotRect: CGRect, sweep: SpectrumSweep, color: Color, lineWidth: CGFloat
    ) {
        guard sweep.pointCount > 1 else { return }
        var path = Path()
        for index in sweep.amplitudes.indices {
            let point = pointFor(
                mhz: sweep.frequencyMHz(at: index), dbm: sweep.amplitudes[index],
                plotRect: plotRect, sweep: sweep
            )
            if index == 0 { path.move(to: point) } else { path.addLine(to: point) }
        }
        context.stroke(path, with: .color(color), lineWidth: lineWidth)
    }

    // MARK: - Import / Export

    private func importCSV() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [
            .commaSeparatedText, .plainText, UTType(filenameExtension: "csv"),
        ].compactMap { $0 }
        panel.begin { response in
            guard response == .OK, let url = panel.url,
                let text = try? String(contentsOf: url, encoding: .utf8),
                let sweep = SpectrumCSVImporter.parse(text, source: url.lastPathComponent)
            else {
                importError = "Could not read a frequency/dBm table from the selected file."
                return
            }
            importError = nil
            controller.loadImport(sweep)
        }
    }

    private func exportCSV() {
        guard let sweep = displayedSweep else { return }
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "LanFi spectrum \(Int(sweep.startMHz))-\(Int(sweep.endMHz)) MHz.csv"
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            try? SpectrumCSVExporter.csv(sweep).write(to: url, atomically: true, encoding: .utf8)
        }
    }
}

/// VoiceOver audio graph for the spectrum trace: the live sweep as a
/// continuous series across frequency, plus the max-hold trace when it is on
/// the same grid. Points are the sweep's evenly spaced accessibility points,
/// so a dense sweep stays a short list and the pitch still follows the trace.
private struct HardwareSpectrumDescriptor: AXChartDescriptorRepresentable {
    let sweep: SpectrumSweep
    let maxHold: SpectrumSweep?

    func makeChartDescriptor() -> AXChartDescriptor {
        let yAxis = AXNumericDataAxisDescriptor(
            title: "dBm",
            range: (maxHold?.amplitudes.min() ?? sweep.amplitudes.min() ?? -110)...(max(
                sweep.amplitudes.max() ?? -20, maxHold?.amplitudes.max() ?? -20)),
            gridlinePositions: []
        ) { value in "\(Int(value.rounded())) dBm" }
        let xAxis = AXNumericDataAxisDescriptor(
            title: "Frequency",
            range: sweep.startMHz...max(sweep.endMHz, sweep.startMHz + 0.001),
            gridlinePositions: []
        ) { value in String(format: "%.1f MHz", value) }
        func series(name: String, source: SpectrumSweep) -> AXDataSeriesDescriptor {
            AXDataSeriesDescriptor(
                name: name,
                isContinuous: true,
                dataPoints: source.accessibilityPoints().map { point in
                    AXDataPoint(
                        x: point.mhz,
                        y: point.dbm,
                        label: String(format: "%.1f MHz, %.1f dBm", point.mhz, point.dbm))
                })
        }
        var allSeries = [series(name: sweep.source, source: sweep)]
        if let maxHold {
            allSeries.append(series(name: "Max hold", source: maxHold))
        }
        return AXChartDescriptor(
            title: "Hardware spectrum trace",
            summary: String(
                format: String(localized: "%.3f to %.3f MHz, %lld points, peak %.1f dBm"),
                sweep.startMHz, sweep.endMHz, sweep.pointCount, sweep.peak()?.dbm ?? 0),
            xAxis: xAxis,
            yAxis: yAxis,
            additionalAxes: [],
            series: allSeries)
    }
}
