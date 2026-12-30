import AppKit
import SwiftUI
import UniformTypeIdentifiers
import LanFiCore

/// Read-only inventory of networks saved in System Settings. Selecting a row
/// opens everything LanFi can legitimately show: the saved name, whether it is
/// in range now, and the live radio details. Passwords are never read; the QR
/// sheet builds a guest code from a password the user types.
struct KnownNetworksToolView: View {
    @ObservedObject var analyzer: AnalyzerViewModel

    @State private var snapshot: KnownNetworksService.Snapshot?
    private var networks: [KnownNetwork] { snapshot?.networks ?? [] }
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var exportError: String?
    @State private var selectedSSID: String?
    @State private var shareTarget: KnownNetwork?
    @State private var filter: KnownNetworkFilter = .all
    @State private var sort: KnownNetworkSort = .name

    private var rows: [KnownNetworkRow] {
        KnownNetworksAnalysis.rows(saved: networks, visible: analyzer.allNetworks)
    }

    private var visibleRows: [KnownNetworkRow] {
        KnownNetworksAnalysis.filtered(rows, filter: filter, sort: sort)
    }

    private var summary: KnownNetworksSummary {
        KnownNetworksAnalysis.summary(rows: rows, visible: analyzer.allNetworks)
    }

    private var selectedRow: KnownNetworkRow? {
        visibleRows.first { $0.id == selectedSSID }
            ?? visibleRows.first
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()
            if let exportError {
                ToolkitErrorBanner(message: exportError)
                    .appContentPadding()
            }
            if let errorMessage {
                ToolkitErrorBanner(message: errorMessage)
                    .appContentPadding()
            }
            if let snapshot {
                HStack {
                    Text("Last successful read")
                    Text(verbatim: snapshot.interface)
                    Text(snapshot.readAt.formatted(date: .abbreviated, time: .standard))
                }
                .font(.caption).foregroundColor(.secondary)
                .padding(.horizontal, DesignToken.Spacing.card)
            }
            if errorMessage != nil && snapshot == nil {
                Spacer()
            } else if isLoading && networks.isEmpty {
                ProgressView("Loading…").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if networks.isEmpty {
                ToolkitEmptyState(
                    icon: "wifi.router",
                    title: "No saved networks",
                    message:
                        "Join a network in System Settings and reload. LanFi lists saved names only and cannot show or export their passwords."
                )
                Spacer()
            } else if visibleRows.isEmpty {
                AppEmptyState(
                    icon: "line.3.horizontal.decrease.circle", title: Text("No matches"),
                    actions: {
                        AppButton("Clear Filters") { filter = .all }
                    })
                Spacer()
            } else {
                HSplitView {
                    list
                        .frame(minWidth: 260, idealWidth: 300, maxWidth: 360)
                    detail
                        .frame(minWidth: 420, maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .task { await load() }
        .onChange(of: visibleRows.map(\.id)) { ids in
            if !ids.contains(where: { $0 == selectedSSID }) { selectedSSID = ids.first }
        }
        .sheet(item: $shareTarget) { network in
            KnownNetworkQRSheet(
                ssid: network.ssid,
                suggestedSecurity: security(for: network.ssid))
        }
    }

    private var headerBar: some View {
        ToolkitHeaderBar(
            content: {
                Text(summaryLine)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            },
            trailing: {
                HStack(spacing: DesignToken.Spacing.small) {
                    Picker("Filter", selection: $filter) {
                        ForEach(KnownNetworkFilter.allCases) { filter in
                            Text(filter.title).tag(filter)
                        }
                    }
                    .labelsHidden()
                    .frame(width: DesignToken.Layout.controlWidthComfortable)
                    Picker("Sort", selection: $sort) {
                        ForEach(KnownNetworkSort.allCases) { sort in
                            Text(sort.title).tag(sort)
                        }
                    }
                    .labelsHidden()
                    .frame(width: DesignToken.Layout.controlWidthMedium)
                    AppButton("Export", systemImage: "square.and.arrow.up", tone: .secondary) {
                        export()
                    }
                    .disabled(visibleRows.isEmpty)
                    AppButton("Reload", systemImage: "arrow.clockwise", isBusy: isLoading, isEnabled: !isLoading) {
                        Task { await load() }
                    }
                }
            }
        )
    }

    /// One plain caption instead of five figures squeezed into a fixed-height
    /// toolbar, where the block used to overflow its row and lose the top gap.
    private var summaryLine: String {
        guard snapshot != nil else { return String(localized: "Passwords are never read.") }
        var parts = [
            String(format: String(localized: "%lld saved"), summary.saved),
            String(format: String(localized: "%lld in range"), summary.inRange),
            String(localized: "Visible networks") + " · " + String(summary.inRange + summary.unsavedVisible),
        ]
        if summary.insecure > 0 {
            parts.append(
                String(format: String(localized: "%lld weak security"), summary.insecure))
        }
        if summary.unsavedVisible > 0 {
            parts.append(
                String(format: String(localized: "%lld visible, not saved"), summary.unsavedVisible))
        }
        parts.append(String(localized: "Passwords are never read."))
        return parts.joined(separator: " · ")
    }

    private var list: some View {
        List(selection: $selectedSSID) {
            ForEach(visibleRows) { row in
                savedRow(row)
                    .tag(row.id)
                    .contextMenu {
                        Button("Create QR Code…") { shareTarget = KnownNetwork(ssid: row.ssid) }
                        Button("Copy SSID") {
                            Clipboard.copy(row.ssid)
                        }
                    }
            }
        }
        .listStyle(.inset)
    }

    private func savedRow(_ row: KnownNetworkRow) -> some View {
        HStack(spacing: DesignToken.Spacing.small) {
            Image(systemName: row.isInRange ? "wifi" : "wifi.slash")
                .font(DesignToken.Typography.tabItem)
                .foregroundColor(row.isInRange ? AppPalette.ok : .secondary)
                .frame(width: DesignToken.Layout.rowIconSlot)
            VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                Text(row.ssid)
                    .font(Theme.Typography.bodyText)
                    .lineLimit(1)
                Text(
                    row.isInRange
                        ? "\(row.channelLabel) · \(row.bssidCount) BSSID\(row.bssidCount == 1 ? "" : "s")"
                        : "Not in range"
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineLimit(1)
            }
            Spacer()
            if let signal = row.best?.signal {
                Text("\(signal)")
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(signal >= -67 ? AppPalette.ok : AppPalette.warning)
            }
            if row.security.isInsecure {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(Theme.Typography.menuIcon)
                    .foregroundColor(AppPalette.warning)
            }
        }
        .padding(.vertical, DesignToken.Spacing.hairline)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var detail: some View {
        if let row = selectedRow {
            ScrollView {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
                    detailHeader(row)
                    securityCard(row)
                    radioDetails(row)
                    accessPointsCard(row)
                    unsavedCard
                    qrCard(row)
                }
                .appContentPadding()
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            ToolkitEmptyState(
                icon: "wifi.router", title: "Select a network",
                message: "Pick a saved network to see its details.")
        }
    }

    private func detailHeader(_ row: KnownNetworkRow) -> some View {
        ResultHeader(
            title: Text(verbatim: row.ssid),
            subtitle: Text(
                verbatim: String(localized: "Saved") + " · "
                    + (row.isInRange
                        ? "\(row.bssidCount) BSSID"
                        : String(localized: "Not visible in this scan"))),
            glyph: .symbol("wifi.router", .accentColor),
            showsCard: false,
            trailing: {
                StatusPill(
                    text: row.isInRange ? String(localized: "In range") : String(localized: "Not in range"),
                    tone: row.isInRange ? .good : .neutral)
            }
        )
    }

    @ViewBuilder
    private func securityCard(_ row: KnownNetworkRow) -> some View {
        if row.isInRange, row.security.isInsecure {
            ToolkitCard {
                HStack(alignment: .top, spacing: DesignToken.Spacing.compact) {
                    Image(systemName: "exclamationmark.shield")
                        .foregroundColor(AppPalette.warning)
                    VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                        Text("\(row.ssid) uses a weak security mode")
                            .font(.callout.weight(.semibold))
                        Text(
                            row.security.isOpen
                                ? "The network is open; traffic is not encrypted over the air."
                                : row.security.isWEP
                                    ? "WEP is cryptographically broken."
                                    : "Legacy WPA should be replaced by WPA2/WPA3."
                        )
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    }
                    Spacer()
                }
            }
        }
    }

    @ViewBuilder
    private func radioDetails(_ row: KnownNetworkRow) -> some View {
        if let match = row.best {
            ToolkitCard {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.compact) {
                    SectionLabel("Live radio")
                    LazyVGrid(
                        columns: [GridItem(.flexible()), GridItem(.flexible())],
                        alignment: .leading, spacing: DesignToken.Spacing.compact
                    ) {
                        DetailRow(label: "Band", value: match.bandLabel)
                        DetailRow(label: "Channel", value: "\(match.channel)")
                        DetailRow(
                            label: "Width",
                            value: match.channelWidthLabel == "-"
                                ? "—" : "\(match.channelWidthLabel) MHz")
                        DetailRow(label: "Security", value: match.security)
                        DetailRow(
                            label: "BSSID",
                            value: match.bssid.isEmpty ? "—" : match.bssid)
                        DetailRow(label: "Signal", value: "\(match.signal) dBm")
                        DetailRow(
                            label: "Quality",
                            value: analyzer.metrics(for: match).map { "\($0.qualityScore)" } ?? "—")
                        DetailRow(label: "Generation", value: match.generationLabel)
                    }
                }
            }
        } else {
            ToolkitCard {
                HStack(alignment: .top, spacing: DesignToken.Spacing.compact) {
                    Image(systemName: "wifi.slash").foregroundColor(.secondary)
                    VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                        Text("This network is not visible right now").font(.callout.weight(.semibold))
                        Text(
                            "System Settings still remembers it, but no beacon with this SSID is in the current scan. Move closer, enable the radio, or reload."
                        )
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private func accessPointsCard(_ row: KnownNetworkRow) -> some View {
        Group {
            if row.isInRange {
                ToolkitCard {
                    VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                        SectionLabel("Access points")
                        ForEach(row.accessPoints.sorted { $0.signal > $1.signal }) { accessPoint in
                            HStack(spacing: DesignToken.Spacing.small) {
                                Text(accessPoint.bssid)
                                    .font(.caption2.monospaced())
                                    .lineLimit(1)
                                Spacer(minLength: 8)
                                Text("ch \(accessPoint.channel) · \(accessPoint.signal) dBm")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundColor(.secondary)
                                Text(accessPoint.security)
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var unsavedCard: some View {
        let unsaved = KnownNetworksAnalysis.unsavedVisible(
            saved: networks, visible: analyzer.allNetworks)
        if !unsaved.isEmpty {
            ToolkitCard {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                    HStack {
                        SectionLabel("Visible, not saved")
                        Spacer()
                        Text("\(unsaved.count)")
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(.secondary)
                    }
                    ForEach(unsaved.prefix(6)) { network in
                        HStack(spacing: DesignToken.Spacing.small) {
                            Image(systemName: "wifi")
                                .font(Theme.Typography.controlIcon)
                                .foregroundColor(.secondary)
                            Text(network.ssid)
                                .font(.caption)
                                .lineLimit(1)
                            Spacer(minLength: 8)
                            Text("\(network.bandLabel) ch \(network.channel) · \(network.signal) dBm")
                                .font(.caption2.monospacedDigit())
                                .foregroundColor(.secondary)
                            if network.security.lowercased().contains("open") {
                                Text("Open network")
                                    .font(.caption2)
                                    .foregroundColor(AppPalette.warning)
                            }
                        }
                    }
                    Text(
                        "These networks are in range but have no saved entry. Join them in System Settings if they belong to you."
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                }
            }
        }
    }

    private func qrCard(_ row: KnownNetworkRow) -> some View {
        ToolkitCard {
            HStack(alignment: .top, spacing: DesignToken.Spacing.medium) {
                Image(systemName: "qrcode")
                    .font(Theme.Typography.leadingGlyph)
                    .foregroundColor(.accentColor)
                VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                    Text("Guest QR code").font(.callout.weight(.semibold))
                    Text(
                        "Create a QR code for guests. You type the password; LanFi does not read the saved one and never stores it."
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
                AppButton("Create QR…", systemImage: "qrcode", tone: .primary) {
                    shareTarget = KnownNetwork(ssid: row.ssid)
                }
            }
        }
    }

    private func security(for ssid: String) -> WiFiQRPayload.Security {
        let value = rows.first { $0.ssid == ssid }?.best?.security.lowercased() ?? ""
        if value.contains("open") || value.contains("none") { return .open }
        if value.contains("wep") { return .wep }
        return .wpa
    }

    private func export() {
        #if DEBUG
            if DemoData.isEnabled, CommandLine.arguments.contains("--demo-export-failure") {
                let missing = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                writeExport(to: missing.appendingPathComponent("report.csv"))
                return
            }
        #endif
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText, .json]
        panel.nameFieldStringValue = "LanFi-known-networks.csv"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        writeExport(to: url)
    }

    private func writeExport(to url: URL) {
        do {
            try KnownNetworksService.export(visibleRows, to: url)
            exportError = nil
        } catch {
            exportError = String(
                format: String(localized: "Export failed: %@"), error.localizedDescription)
        }
    }

    private func load() async {
        #if DEBUG
            if DemoData.isEnabled {
                snapshot = KnownNetworksService.Snapshot(
                    interface: "Demo", readAt: Date(),
                    networks: [KnownNetwork(ssid: "Loft"), KnownNetwork(ssid: "Demo office")])
                return
            }
        #endif
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            snapshot = try await Task.detached(priority: .userInitiated) {
                try KnownNetworksService().preferredNetworks()
            }.value
        } catch {
            errorMessage = String(localized: "Could not read saved networks")
        }
    }
}

struct KnownNetworkQRSheet: View {
    let ssid: String
    let suggestedSecurity: WiFiQRPayload.Security

    @Environment(\.dismiss) private var dismiss
    @State private var password = ""
    @State private var security: WiFiQRPayload.Security = .wpa
    @State private var didCopy = false
    private var canShare: Bool { security == .open || !password.isEmpty }

    private var payload: String {
        WiFiQRPayload.string(ssid: ssid, password: password, security: security)
    }

    private var image: NSImage? {
        canShare ? QRCode.image(for: payload, scale: 10) : nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.large) {
            AppSheetHeader(
                icon: "qrcode",
                title: "Guest QR code",
                subtitle: "Scanning joins the network without typing the password."
            )

            HStack(alignment: .top, spacing: DesignToken.Spacing.section) {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
                    field("Network") {
                        Text(ssid)
                            .font(Theme.Typography.bodyText)
                            .lineLimit(1)
                            .textSelection(.enabled)
                    }
                    field("Security") {
                        Picker("Security", selection: $security) {
                            ForEach(WiFiQRPayload.Security.allCases) { option in
                                Text(option.title).tag(option)
                            }
                        }
                        .labelsHidden()
                        .frame(width: 210)
                    }
                    field("Password") {
                        SecureField("Password", text: $password)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: 240)
                            .disabled(security == .open)
                    }
                    Text(
                        "The password is only used to build this code. LanFi does not store it and cannot read the saved password from System Settings."
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                    AppButton(
                        didCopy ? "Copied" : "Copy as text",
                        isEnabled: canShare
                    ) {
                        Clipboard.copy(payload)
                        didCopy = true
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(spacing: DesignToken.Spacing.small) {
                    if !canShare {
                        Text("Password")
                            .foregroundColor(.secondary)
                            .frame(width: 220, height: 220)
                    } else if let image {
                        Image(nsImage: image)
                            .interpolation(.none)
                            .resizable()
                            .frame(width: 220, height: 220)
                            .background(Color.white, in: RoundedRectangle(cornerRadius: DesignToken.Radius.card))
                    } else {
                        Color.clear
                            .frame(width: 220, height: 220)
                            .appCardSurface()
                            .overlay(
                                Text("QR generation failed")
                                    .font(.caption)
                                    .foregroundColor(.secondary))
                    }
                    if let image {
                        ShareLink(
                            item: Image(nsImage: image), preview: SharePreview(ssid, image: Image(nsImage: image))
                        ) {
                            Label("Share QR Code", systemImage: "square.and.arrow.up")
                        }
                    }
                }
            }

            HStack {
                Spacer()
                Button("Close") { dismiss() }
                    .keyboardShortcut(.cancelAction)
            }
        }
        .appSheet(width: DesignToken.Layout.sheetWidth)
        .onAppear { security = suggestedSecurity }
        .onChange(of: security) { _ in didCopy = false }
        .onChange(of: password) { _ in didCopy = false }
    }

    private func field<Content: View>(
        _ label: LocalizedStringKey, @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
            Text(label).font(.caption).foregroundColor(.secondary)
            content()
        }
    }
}
