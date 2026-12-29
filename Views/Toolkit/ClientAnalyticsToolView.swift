import AppKit
import SwiftUI
import LanFiCore

/// P1.3 Client analytics. Beacon client counts are optional; the
/// frame-level table needs a short monitor capture, which macOS often denies on
/// built-in adapters, so the screen works with either source alone.
struct ClientAnalyticsToolView: View {
    @ObservedObject var analyzer: AnalyzerViewModel

    @State private var capturedAt: Date?
    @State private var observations: [ClientObservation] = []
    @State private var channelAirtime: [ChannelAirtimeEntry] = []

    @State private var isCapturing = false
    @State private var captureError: String?
    @State private var interfaces: [String] = []
    @State private var selectedInterface = "en0"
    @State private var selection: String?
    @State private var selectedClient: ClientObservation?

    private var snapshot: ClientAnalyticsSnapshot {
        ClientAnalyticsSnapshot.build(
            networks: analyzer.allNetworks, observations: observations,
            channelAirtime: channelAirtime)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.large) {
                summary
                captureBar
                apTable
                if !channelAirtime.isEmpty {
                    channelAirtimeTable
                }
                if !observations.isEmpty {
                    clientTable
                } else if capturedAt != nil {
                    Text(
                        "No client frames yet. Built-in Apple adapters often deliver zero monitor frames; use an external adapter."
                    )
                    .font(.caption).foregroundColor(.secondary)
                }
                insights
            }
            .appContentPadding()
        }
        .sheet(item: $selectedClient) { client in
            ClientDetailView(
                observation: client,
                network: ClientAnalyticsSnapshot.network(for: client, in: analyzer.allNetworks))
        }
        .onChange(of: selectedClient) { client in
            if client == nil { selection = nil }
        }
        .onAppear {
            #if DEBUG
                if DemoData.isEnabled && CommandLine.arguments.contains("--demo-clients") {
                    guard
                        let network = analyzer.allNetworks.filter({ $0.ssid == "Loft" }).max(by: {
                            $0.signal < $1.signal
                        })
                    else { return }
                    capturedAt = Date()
                    observations = [
                        ClientObservation(
                            mac: "02:00:00:00:00:01", bssid: network.bssid, vendor: "Demo",
                            rssi: -55, frames: 12, retries: 2, airtimeMicroseconds: 5400,
                            firstSeen: capturedAt, lastSeen: capturedAt)
                    ]
                    return
                }
            #endif
            interfaces = LiveCaptureService.interfaceNames()
            if interfaces.contains("en0") {
                selectedInterface = "en0"
            } else if let first = interfaces.first {
                selectedInterface = first
            }
        }
    }

    private var summary: some View {
        HStack(spacing: DesignToken.Spacing.medium) {
            AppCard {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                    SectionLabel("Advertised clients")
                    if let archived = analyzer.loadedSession {
                        Text(
                            verbatim: archived.displayName + " · "
                                + archived.createdAt.formatted(date: .abbreviated, time: .standard)
                        )
                        .font(.caption).foregroundColor(.secondary)
                    } else if let date = analyzer.lastScanDate {
                        Text(date.formatted(date: .abbreviated, time: .standard)).font(.caption).foregroundColor(
                            .secondary)
                    }
                    HStack(spacing: DesignToken.Spacing.large) {
                        StatTile(
                            value: snapshot.advertisedClientCount.map(String.init) ?? "—",
                            label: "Across APs")
                        StatTile(
                            value: "\(snapshot.reportingAccessPoints)/\(snapshot.accessPointCount)",
                            label: "Reporting APs", tint: AppPalette.info)
                        StatTile(
                            value: "\(snapshot.unknownAccessPoints)", label: "Unknown",
                            tint: AppPalette.muted)
                    }
                }
            }
            AppCard {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                    SectionLabel("Captured frames")
                    if let capturedAt {
                        Text(
                            verbatim: selectedInterface + " · "
                                + capturedAt.formatted(date: .abbreviated, time: .standard)
                        )
                        .font(.caption).foregroundColor(.secondary)
                    } else if isCapturing {
                        Text("Running").font(.caption).foregroundColor(.secondary)
                    } else if captureError != nil {
                        Text("Failed").font(.caption).foregroundColor(.secondary)
                    } else {
                        Text("No capture loaded").font(.caption).foregroundColor(.secondary)
                    }
                    HStack(spacing: DesignToken.Spacing.large) {
                        StatTile(
                            value: capturedAt == nil ? "—" : "\(snapshot.capturedClients)", label: "Unique clients",
                            tint: AppPalette.ok)
                        StatTile(value: capturedAt == nil ? "—" : "\(snapshot.capturedFrames)", label: "Frames")
                        StatTile(
                            value: snapshot.averageCapturedRSSI.map { "\($0) dBm" } ?? "—",
                            label: "Avg RSSI", tint: AppPalette.warning)
                    }
                }
            }
        }
    }

    private var captureBar: some View {
        AppCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    Picker("Interface", selection: $selectedInterface) {
                        ForEach(interfaces, id: \.self) { Text($0).tag($0) }
                    }
                    .labelsHidden()
                    .disabled(isCapturing || capturedAt != nil)
                    .frame(width: DesignToken.Layout.controlWidthComfortable)
                    AppButton(
                        isCapturing ? "Capturing…" : "Capture 10 s of client frames",
                        systemImage: "dot.radiowaves.left.and.right", tone: .primary,
                        isBusy: isCapturing, isEnabled: !isCapturing && !interfaces.isEmpty
                    ) {
                        capture()
                    }
                    Spacer()
                    if capturedAt != nil || captureError != nil {
                        AppButton("Clear capture", tone: .quiet) {
                            captureError = nil
                            capturedAt = nil
                            selectedClient = nil
                            selection = nil
                            observations = []
                            channelAirtime = []
                        }
                    }
                }
                Text(
                    "Beacon client counts need no permission. Frame-level clients need monitor mode; built-in Apple adapters frequently return no frames, so an external adapter is the reliable path."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                if interfaces.isEmpty {
                    Text("No interfaces found").font(.caption).foregroundColor(.secondary)
                }
                if let captureError {
                    Text(captureError).font(.caption).foregroundColor(AppPalette.danger)
                }
            }
        }
    }

    @ViewBuilder
    private var apTable: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            HStack {
                SectionLabel("Access point load")
                Spacer()
            }
            if snapshot.busiestAccessPoints.isEmpty {
                Text(
                    snapshot.reportingAccessPoints == 0
                        ? String(localized: "No access point advertised a client count in this scan.")
                        : String(localized: "Clients") + " · 0"
                )
                .font(.caption)
                .foregroundColor(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .appContentPadding()
                .background(
                    DesignToken.Surface.subtleFill,
                    in: RoundedRectangle(cornerRadius: DesignToken.Radius.control))
            } else {
                AppTable(
                    columns: [
                        AppTableColumn(
                            id: "ssid", title: "SSID", minWidth: 120,
                            value: { .text($0.ssid) }
                        ) { Text($0.ssid) },
                        AppTableColumn(
                            id: "bssid", title: "BSSID", minWidth: 140,
                            value: { .text($0.bssid) }
                        ) { Text($0.bssid).font(.caption.monospaced()) },
                        AppTableColumn(
                            id: "band", title: "Band", minWidth: 60,
                            value: { .text($0.band) }
                        ) { Text($0.band) },
                        AppTableColumn(
                            id: "channel", title: "Ch", minWidth: 44,
                            value: { .number($0.channel) }
                        ) { Text("\($0.channel)").monospacedDigit() },
                        AppTableColumn(
                            id: "clients", title: "Clients", minWidth: 100,
                            value: { .number($0.clients) }
                        ) { row in
                            HStack(spacing: DesignToken.Spacing.tight) {
                                Text("\(row.clients)").monospacedDigit().bold()
                                ProgressView(
                                    value: Double(min(row.clients, 30)), total: 30
                                )
                                .progressViewStyle(.linear)
                                .frame(width: 46)
                            }
                        },
                        AppTableColumn(
                            id: "utilization", title: "Util", minWidth: 50,
                            value: { .number($0.utilization) }
                        ) { row in
                            Text(row.utilization.map { "\($0)%" } ?? "—")
                                .monospacedDigit()
                                .foregroundColor(
                                    (row.utilization ?? 0) >= 60
                                        ? AppPalette.warning : .secondary)
                        },
                        AppTableColumn(
                            id: "signal", title: "RSSI", minWidth: 80,
                            value: { .number($0.signal) }
                        ) { Text("\($0.signal) dBm").monospacedDigit() },
                    ],
                    rows: snapshot.busiestAccessPoints, initialKey: "clients",
                    ascending: false
                )
                .frame(height: ToolkitTableHeight.rows(snapshot.busiestAccessPoints.count))
            }
        }
    }

    /// G7: who actually reserved the channel's airtime. Transmitter-side, so
    /// it answers "is the congestion mine?" without opening Wireshark.
    private var channelAirtimeTable: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            HStack {
                SectionLabel("Channel airtime")
                Spacer()
                if channelAirtime.contains(where: \.isLegacy) {
                    Text("Legacy 802.11b present")
                        .font(.caption2.bold())
                        .foregroundColor(AppPalette.warning)
                }
            }
            AppTable(
                columns: [
                    AppTableColumn(
                        id: "ssid", title: "SSID", minWidth: 120,
                        value: { .text($0.ssid) }
                    ) { Text($0.ssid).lineLimit(1) },
                    AppTableColumn(
                        id: "bssid", title: "BSSID", minWidth: 140,
                        value: { .text($0.bssid) }
                    ) { Text($0.bssid).font(.caption.monospaced()) },
                    AppTableColumn(
                        id: "frames", title: "Frames", minWidth: 60,
                        value: { .number($0.frames) }
                    ) { Text("\($0.frames)").monospacedDigit() },
                    AppTableColumn(
                        id: "airtime", title: "Airtime", minWidth: 80,
                        value: { .number($0.airtimeMicroseconds) }
                    ) { Text("\($0.airtimeMilliseconds) ms").monospacedDigit() },
                    AppTableColumn(
                        id: "share", title: "Share", minWidth: 70,
                        value: { .number($0.share.map { Int(($0 * 100).rounded()) }) }
                    ) { row in
                        Text(row.share.map { "\(Int(($0 * 100).rounded()))%" } ?? "—")
                            .monospacedDigit()
                            .foregroundColor((row.share ?? 0) >= 0.4 ? AppPalette.warning : .secondary)
                    },
                    AppTableColumn(
                        id: "legacy", title: "11b", minWidth: 50,
                        value: { .text($0.isLegacy ? "Yes" : "No") }
                    ) { row in
                        Text(row.isLegacy ? "Yes" : "—")
                            .foregroundColor(row.isLegacy ? AppPalette.warning : .secondary)
                            .help(
                                row.isLegacy
                                    ? "\(row.legacyFrames) directed data frames at 1–11 Mbit/s"
                                    : "No legacy-rate data frames")
                    },
                ],
                rows: snapshot.channelAirtime, initialKey: "airtime", ascending: false
            )
            .frame(height: ToolkitTableHeight.rows(snapshot.channelAirtime.count))
        }
    }

    private var clientTable: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            HStack {
                SectionLabel("Captured clients")
                Spacer()
            }
            AppTable(
                columns: [
                    AppTableColumn(
                        id: "mac", title: "MAC", minWidth: 120,
                        value: { .text($0.mac) }
                    ) { Text($0.mac).font(.caption.monospaced()) },
                    AppTableColumn(
                        id: "vendor", title: "Vendor", minWidth: 140,
                        value: { .text($0.vendor) }
                    ) { Text($0.vendor).font(.caption2) },
                    AppTableColumn(
                        id: "bssid", title: "BSSID", minWidth: 140,
                        value: { .text($0.bssid) }
                    ) { Text($0.bssid).font(.caption.monospaced()) },
                    AppTableColumn(
                        id: "frames", title: "Frames", minWidth: 60,
                        value: { .number($0.frames) }
                    ) { Text("\($0.frames)").monospacedDigit() },
                    AppTableColumn(
                        id: "retries", title: "Retries", minWidth: 80,
                        value: { column in
                            let rate =
                                column.frames > 0
                                ? Int((Double(column.retries) / Double(column.frames) * 100).rounded())
                                : 0
                            return .number(rate * 1000 + min(column.retries, 999))
                        }
                    ) { row in
                        Text(
                            row.frames > 0
                                ? "\(row.retries) (\(Int((Double(row.retries) / Double(row.frames) * 100).rounded()))%)"
                                : "—"
                        ).monospacedDigit()
                    },
                    AppTableColumn(
                        id: "airtime", title: "Airtime", minWidth: 80,
                        value: { .number($0.airtimeMicroseconds) }
                    ) { Text("\($0.airtimeMicroseconds / 1000) ms").monospacedDigit() },
                    AppTableColumn(
                        id: "rssi", title: "RSSI", minWidth: 70,
                        value: { .number($0.rssi) }
                    ) { Text($0.rssi.map { "\($0) dBm" } ?? "—") },
                    AppTableColumn(
                        id: "probes", title: "Probes", minWidth: 140,
                        value: { .text($0.probes.joined(separator: ", ")) }
                    ) { row in
                        Text(row.probes.isEmpty ? "—" : row.probes.joined(separator: ", "))
                            .lineLimit(1)
                            .help(row.probes.joined(separator: "\n"))
                    },
                    AppTableColumn(
                        id: "details", title: "", minWidth: 40, isSortable: false,
                        value: { _ in .text("") }
                    ) { row in
                        Button {
                            selection = row.id
                            selectedClient = row
                        } label: {
                            Image(systemName: "info.circle")
                        }
                        .buttonStyle(.plain)
                        .help("Client card, capabilities and signal locator")
                        .accessibilityLabel("Client card, capabilities and signal locator")
                    },
                ],
                rows: observations, initialKey: "frames", ascending: false,
                selection: $selection
            )
            .frame(height: ToolkitTableHeight.rows(observations.count))
            .onChange(of: selection) { id in
                guard let id, let match = observations.first(where: { $0.id == id })
                else { return }
                selectedClient = match
            }
        }
    }

    private var insights: some View {
        AppCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                SectionLabel("What this means")
                ForEach(Array(snapshot.insights.enumerated()), id: \.offset) { _, insight in
                    HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                        Image(systemName: "info.circle")
                            .font(.caption)
                            .foregroundColor(AppPalette.info)
                        Text(insight)
                            .font(.caption)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                    }
                }
                if snapshot.insights.isEmpty {
                    Text("No records")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private func capture() {
        guard !isCapturing else { return }
        isCapturing = true
        captureError = nil
        capturedAt = nil
        selection = nil
        selectedClient = nil
        observations = []
        channelAirtime = []
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("lanfi-analytics-\(UUID().uuidString).pcap")
        let options = LiveCaptureOptions(
            interfaceName: selectedInterface, duration: 10, outputURL: url, monitorMode: true)
        Task {
            do {
                _ = try await Task.detached(priority: .userInitiated) {
                    try await LiveCaptureService.capture(options)
                }.value
                let data = try PcapAnalyzer.mappedData(at: url)
                let (clients, airtime) = try await Task.detached(priority: .userInitiated) {
                    (try PcapAnalyzer.clients(data: data), try PcapAnalyzer.channelAirtime(data: data))
                }.value
                await MainActor.run {
                    isCapturing = false
                    capturedAt = clients.compactMap(\.lastSeen).max() ?? Date()
                    channelAirtime = airtime
                    observations = clients.map { client in
                        ClientObservation(
                            mac: client.mac,
                            bssid: client.bssid,
                            vendor: OUIParser.vendor(for: client.mac),
                            rssi: client.rssi,
                            frames: client.frameCount,
                            probes: client.probeSSIDs,
                            retries: client.retryFrames,
                            airtimeMicroseconds: client.airtimeMicroseconds,
                            firstSeen: client.firstSeen,
                            lastSeen: client.lastSeen,
                            capabilities: client.capabilities
                        )
                    }
                }
            } catch {
                await MainActor.run {
                    isCapturing = false
                    captureError = String(format: String(localized: "Capture failed: %@"), error.localizedDescription)
                }
            }
        }
    }
}
