import AppKit
import SwiftUI

/// One label for the star button's tooltip and VoiceOver name.
private func favouriteActionLabel(isFavourite: Bool) -> String {
    isFavourite
        ? String(localized: "Remove from favourites")
        : String(localized: "Add to favourites")
}

/// The device shelf: every device the LAN scanner has ever seen, with the
/// user's names, types, favourites, availability, risk findings and history.
struct DeviceShelfView: View {
    @ObservedObject var model: DeviceShelfViewModel
    /// The shelf lives beside the scan it is fed by; an empty one should take
    /// the user there instead of telling them to find it themselves.
    var onScanRequested: (() -> Void)?
    @State private var aliasDraft = ""
    @State private var notesDraft = ""
    @State private var aliasSaveTask: Task<Void, Never>?
    @State private var serialDraft = ""
    @State private var locationDraft = ""
    @State private var showingClearConfirm = false
    @State private var showingQR = false
    @State private var wakeStatus: String?
    @State private var renameTarget: ShelfDevice?
    @State private var renameText = ""
    @State private var forgetTarget: ShelfDevice?

    var body: some View {
        // The shelf can be taller than the window (header, table and inspector),
        // and an unbounded child used to push the whole tool header off-screen.
        // Scrolling here keeps every sibling at its intrinsic height.
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
                header
                if model.devices.isEmpty {
                    ToolkitCard {
                        ToolkitEmptyState(
                            icon: "square.stack.3d.up",
                            title: "The shelf fills itself",
                            message:
                                "Run a scan on the Scan tab. Every device that answers is kept here with its name, type, ports, availability and history — even when it is offline."
                        )
                        if let onScanRequested {
                            HStack {
                                Spacer()
                                AppButton("Scan now", tone: .primary, action: onScanRequested)
                                Spacer()
                            }
                            .padding(.bottom, DesignToken.Spacing.section)
                        }
                    }
                } else {
                    HStack(alignment: .top, spacing: DesignToken.Spacing.medium) {
                        table
                        inspector
                            .frame(width: 290)
                    }
                }
            }
            .appContentPadding()
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .onAppear { syncDrafts() }
        .onChange(of: model.selectedID) { _ in syncDrafts() }
        .onChange(of: model.selectedDevice?.alias) { _ in syncDrafts() }
        .onDisappear {
            commitAlias()
            commitAssetFields()
        }
        .sheet(isPresented: $showingQR) {
            qrSheet
        }
        .alert(
            String(localized: "Name this device"),
            isPresented: Binding(
                get: { renameTarget != nil },
                set: { if !$0 { renameTarget = nil } })
        ) {
            TextField(String(localized: "Name"), text: $renameText)
            Button("Save") {
                if let target = renameTarget {
                    model.setAlias(renameText, for: target.id)
                }
                renameTarget = nil
            }
            Button("Cancel", role: .cancel) { renameTarget = nil }
        } message: {
            Text("The name survives rescans and DHCP address changes.")
        }
        .confirmationDialog(
            String(localized: "Forget this device?"),
            isPresented: Binding(
                get: { forgetTarget != nil },
                set: { if !$0 { forgetTarget = nil } }),
            presenting: forgetTarget
        ) { device in
            Button("Forget", role: .destructive) {
                model.forget(device.id)
                forgetTarget = nil
            }
            Button("Cancel", role: .cancel) { forgetTarget = nil }
        } message: { device in
            Text("\(device.displayName) and its history will be removed.")
        }
        .confirmationDialog(
            String(localized: "Forget every device on the shelf?"),
            isPresented: $showingClearConfirm
        ) {
            Button("Remove all", role: .destructive) { model.clearAll() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Names, notes and history are deleted. The next scan starts a new shelf.")
        }
    }

    // MARK: - Header

    private var header: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.compact) {
                // Filter, search and export share one row: they all narrow or
                // act on the same list, and stacked on separate lines the filter
                // looked like a section of its own with a stray divider.
                HStack(spacing: DesignToken.Spacing.medium) {
                    Picker("Filter", selection: $model.filter) {
                        ForEach(DeviceShelfViewModel.Filter.allCases) { filter in
                            Text(filter.title).tag(filter)
                        }
                    }
                    .pickerStyle(.segmented)
                    .labelsHidden()
                    .fixedSize()
                    .layoutPriority(2)
                    .help("Which devices the shelf lists")

                    searchField

                    Spacer(minLength: DesignToken.Spacing.small)

                    exportMenu
                }

                HStack(spacing: DesignToken.Spacing.section) {
                    ToolkitMetric(title: "Devices", value: "\(model.devices.count)")
                    ToolkitMetric(title: "Online", value: "\(model.onlineCount)", tint: .green)
                    ToolkitMetric(
                        title: "Favourites", value: "\(model.favouriteCount)", tint: .yellow)
                    ToolkitMetric(
                        title: "With risks", value: "\(model.riskyDeviceCount)",
                        tint: model.riskyDeviceCount > 0 ? .orange : .primary)
                    ToolkitMetric(
                        title: "Warranty", value: "\(model.warrantyAttentionCount)",
                        tint: model.warrantyAttentionCount > 0 ? .orange : .primary)
                    Spacer()
                    if let merged = model.lastMergedAt {
                        Text(
                            String(
                                format: String(localized: "Shelf updated %@"),
                                merged.formatted(.relative(presentation: .named)))
                        )
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    } else if let subnet = model.lastScanSubnet {
                        Text(subnet)
                            .font(.caption2.monospaced())
                            .foregroundColor(.secondary)
                    }
                }
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: DesignToken.Spacing.tight) {
            Image(systemName: "magnifyingglass")
                .font(.caption)
                .foregroundColor(.secondary)
            TextField(
                String(localized: "Search name, IP, vendor, MAC…"), text: $model.searchText
            )
            .textFieldStyle(.plain)
            .frame(minWidth: 140, maxWidth: .infinity)
            if !model.searchText.isEmpty {
                Button {
                    model.searchText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
                .help("Clear search")
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, DesignToken.Spacing.small)
        .padding(.vertical, DesignToken.Spacing.tight)
        .frame(minWidth: 180, maxWidth: 320, alignment: .leading)
        .background(
            Theme.Surface.controlFill,
            in: RoundedRectangle(cornerRadius: DesignToken.Radius.control)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignToken.Radius.control)
                .stroke(Theme.Surface.border, lineWidth: Theme.Stroke.hairline)
        )
        .layoutPriority(1)
    }

    private var exportMenu: some View {
        Menu {
            Button(String(localized: "Export CSV…")) { export(.csv) }
            Button(String(localized: "Export JSON…")) { export(.json) }
            Button(String(localized: "QR labels (PDF)…")) { exportLabels() }
            Divider()
            Button(String(localized: "Copy as text")) { copyToPasteboard() }
            Button(String(localized: "Forget all…"), role: .destructive) {
                showingClearConfirm = true
            }
        } label: {
            Label(String(localized: "Export"), systemImage: "square.and.arrow.up")
                .font(.caption)
        }
        .appMenuStyle()
        .help("Export the shelf")
    }

    // MARK: - Table

    private var table: some View {
        ToolkitCard(padding: 0) {
            VStack(spacing: 0) {
                HStack {
                    SectionLabel("Devices")
                    Spacer()
                    Text(String(format: String(localized: "%lld shown"), model.filteredDevices.count))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, DesignToken.Spacing.card)
                .padding(.top, DesignToken.Spacing.medium)
                .padding(.bottom, DesignToken.Spacing.tight)

                AppTable(
                    columns: [
                        AppTableColumn(
                            id: "favourite", title: "", minWidth: 20,
                            value: { .flag($0.isFavourite) }
                        ) { device in
                            Button {
                                model.toggleFavourite(device.id)
                            } label: {
                                Image(systemName: device.isFavourite ? "star.fill" : "star")
                                    .font(.caption2)
                                    .foregroundColor(
                                        device.isFavourite ? .yellow : .secondary.opacity(0.5))
                            }
                            .buttonStyle(.plain)
                            .help(favouriteActionLabel(isFavourite: device.isFavourite))
                            .accessibilityLabel(favouriteActionLabel(isFavourite: device.isFavourite))
                        },
                        AppTableColumn(
                            id: "device", title: "Device", minWidth: 180,
                            value: { .text($0.displayName) }
                        ) { device in
                            HStack(spacing: DesignToken.Spacing.micro) {
                                Circle()
                                    .fill(
                                        device.isOnline
                                            ? Color.green : Color.secondary.opacity(0.35)
                                    )
                                    .frame(width: DesignToken.Layout.statusDot, height: DesignToken.Layout.statusDot)
                                Image(systemName: device.category.icon)
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                    .frame(width: DesignToken.Layout.rowIconSlot)
                                Text(device.displayName)
                                    .font(.caption)
                                    .lineLimit(1)
                                if device.isNew {
                                    Text("NEW")
                                        .font(DesignToken.Typography.micro)
                                        .padding(.horizontal, DesignToken.Spacing.tight)
                                        .padding(.vertical, DesignToken.Spacing.hairline)
                                        .background(Color.orange.opacity(0.2), in: Capsule())
                                }
                            }
                        },
                        AppTableColumn(
                            id: "hostname", title: "Hostname", minWidth: 120,
                            value: { .text($0.hostname) }
                        ) { device in
                            Text(device.hostname ?? "—")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        },
                        AppTableColumn(
                            id: "ip", title: "IP", minWidth: 100,
                            value: { .text($0.ip) }
                        ) { device in
                            Text(device.ip)
                                .font(.caption.monospaced())
                        },
                        AppTableColumn(
                            id: "vendor", title: "Vendor", minWidth: 120,
                            value: { .text($0.vendor) }
                        ) { device in
                            Text(device.vendor ?? "—")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                        },
                        AppTableColumn(
                            id: "ports", title: "Ports", minWidth: 80,
                            value: { .number($0.openPorts.count) }
                        ) { device in
                            Text(
                                device.openPorts.isEmpty
                                    ? "—"
                                    : device.openPorts.prefix(4).map(String.init)
                                        .joined(separator: ",")
                            )
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(.secondary)
                        },
                        AppTableColumn(
                            id: "rtt", title: "RTT", minWidth: 70,
                            value: { .number($0.latencyMs) }
                        ) { device in
                            Text(ToolkitFormat.milliseconds(device.latencyMs))
                                .font(.caption2.monospacedDigit())
                                .foregroundColor(.secondary)
                        },
                        AppTableColumn(
                            id: "availability", title: "Availability", minWidth: 80,
                            value: { .number($0.availabilityPercent) }
                        ) { device in
                            Text(
                                device.availabilityPercent.map {
                                    String(format: "%.0f%%", $0)
                                } ?? "—"
                            )
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(.secondary)
                        },
                        AppTableColumn(
                            id: "warranty", title: "Warranty", minWidth: 72,
                            value: { device in
                                switch device.warranty {
                                case .active(let days), .expiring(let days): return .number(days)
                                case .expired: return .number(0)
                                case .unknown: return .none
                                }
                            }
                        ) { device in
                            switch device.warranty {
                            case .unknown:
                                Text("—")
                                    .font(.caption2)
                                    .foregroundColor(.secondary.opacity(0.6))
                            case .active(let days):
                                Text("\(days) d")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundColor(.secondary)
                            case .expiring(let days):
                                Text(days == 0 ? String(localized: "today") : "\(days) d")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundColor(.orange)
                            case .expired:
                                Text(String(localized: "expired"))
                                    .font(.caption2)
                                    .foregroundColor(.red)
                            }
                        },
                        AppTableColumn(
                            id: "lastSeen", title: "Last seen", minWidth: 95,
                            value: { .number($0.lastSeen.timeIntervalSince1970) }
                        ) { device in
                            Text(
                                device.isOnline
                                    ? String(localized: "now")
                                    : device.lastSeen.formatted(.relative(presentation: .named))
                            )
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        },
                    ],
                    rows: model.filteredDevices, initialKey: "ip",
                    selection: $model.selectedID,
                    rowMenu: { shelfMenu($0) }
                )
                .frame(
                    height: ToolkitTableHeight.rows(
                        model.filteredDevices.count, row: 26, maximum: 640))
            }
        }
    }

    @ViewBuilder
    private func shelfMenu(_ device: ShelfDevice) -> some View {
        Button(device.isFavourite ? "Remove from favourites" : "Add to favourites") {
            model.toggleFavourite(device.id)
        }
        Button("Rename…") {
            renameTarget = device
            renameText = device.alias ?? device.displayName
        }
        Divider()
        Button("Copy name") { copyText(device.displayName) }
        Button("Copy IP address") { copyText(device.ip) }
        Button("Copy details") { copyText(deviceDetails(device)) }
        if let mac = device.mac {
            Button("Wake on LAN") { wake(device, mac: mac) }
        }
        Divider()
        Button("Forget device", role: .destructive) { forgetTarget = device }
    }

    private func copyText(_ text: String) {
        Clipboard.copy(text)
    }

    private func deviceDetails(_ device: ShelfDevice) -> String {
        [
            device.displayName,
            "IP: \(device.ip)",
            "MAC: \(device.mac ?? "—")",
            "Hostname: \(device.hostname ?? "—")",
            "Vendor: \(device.vendor ?? "—")",
            "Model: \(device.makeLabel)",
            "Type: \(device.category.title)",
            "Ports: \(device.openPorts.map(String.init).joined(separator: ", "))",
        ].joined(separator: "\n")
    }

    // MARK: - Inspector

    private var inspector: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                if let device = model.selectedDevice {
                    HStack(spacing: DesignToken.Spacing.small) {
                        Image(systemName: device.category.icon)
                            .font(.title3)
                            .foregroundColor(.accentColor)
                        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                            Text(device.displayName)
                                .font(.headline)
                                .lineLimit(2)
                            Text(device.ip)
                                .font(.caption2.monospaced())
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        Button {
                            model.toggleFavourite(device.id)
                        } label: {
                            Image(systemName: device.isFavourite ? "star.fill" : "star")
                                .foregroundColor(device.isFavourite ? .yellow : .secondary)
                        }
                        .buttonStyle(.plain)
                        .help(favouriteActionLabel(isFavourite: device.isFavourite))
                        .accessibilityLabel(favouriteActionLabel(isFavourite: device.isFavourite))
                    }

                    HStack(spacing: DesignToken.Spacing.micro) {
                        StatusPill(
                            text: device.isOnline
                                ? String(localized: "Online") : String(localized: "Offline"),
                            tone: device.isOnline ? .good : .neutral)
                        if let availability = device.availabilityPercent {
                            StatusPill(
                                text: String(
                                    format: String(localized: "%.0f%% available"), availability),
                                tone: availability >= 90 ? .good : (availability >= 50 ? .warning : .bad))
                        }
                    }

                    Divider()

                    TextField(
                        String(localized: "Name"),
                        text: Binding(
                            get: { aliasDraft },
                            set: { aliasDraft = $0 }
                        )
                    )
                    .textFieldStyle(.roundedBorder)
                    .font(.caption)
                    .onSubmit { commitAlias() }
                    .onChange(of: aliasDraft) { _ in scheduleAliasSave() }
                    .help(
                        String(
                            localized:
                                "Your name for this device; it survives rescans and DHCP changes"))

                    Picker(
                        "Type",
                        selection: Binding(
                            get: { model.device(id: device.id)?.category ?? device.category },
                            set: { model.setCategory($0, for: device.id) }
                        )
                    ) {
                        ForEach(DeviceCategory.allCases) { category in
                            Label(category.title, systemImage: category.icon).tag(category)
                        }
                    }
                    .font(.caption)

                    InspectorRow("Manufacturer", device.makeLabel)
                    if let model = device.model, !model.isEmpty {
                        InspectorRow("Model", model)
                    }
                    if let version = device.version, !version.isEmpty {
                        InspectorRow("Version", version)
                    }
                    if let role = device.role, !role.isEmpty {
                        InspectorRow("Role", role)
                    }
                    InspectorRow("Hostname", device.hostname ?? "—")
                    InspectorRow("MAC", device.mac ?? "—")
                    InspectorRow("Source", model.lastScanSubnet ?? "—")
                    InspectorRow(
                        "First seen",
                        device.firstSeen.formatted(date: .abbreviated, time: .shortened))
                    InspectorRow(
                        "Last seen",
                        device.lastSeen.formatted(date: .abbreviated, time: .shortened))

                    Divider()
                    HStack {
                        SectionLabel("Asset")
                        Spacer()
                        if device.warranty.needsAttention {
                            StatusPill(text: device.warranty.title, tone: .warning)
                        }
                    }
                    InspectorRow("Asset tag", device.assetTag ?? "—")
                    assetField("Serial number", text: $serialDraft)
                    assetField("Location", text: $locationDraft)
                    HStack(spacing: DesignToken.Spacing.micro) {
                        Text("Purchased").font(.caption2).foregroundColor(.secondary)
                        Spacer()
                        DatePicker(
                            "",
                            selection: Binding(
                                get: { device.purchaseDate ?? Date() },
                                set: { model.setPurchaseDate($0, for: device.id) }),
                            displayedComponents: .date
                        )
                        .labelsHidden()
                        .controlSize(.mini)
                        if device.purchaseDate != nil {
                            AppButton("Clear", tone: .quiet) { model.setPurchaseDate(nil, for: device.id) }
                                .font(.caption2)
                        }
                    }
                    HStack(spacing: DesignToken.Spacing.micro) {
                        Text("Warranty ends").font(.caption2).foregroundColor(.secondary)
                        Spacer()
                        DatePicker(
                            "",
                            selection: Binding(
                                get: { device.warrantyEnd ?? Date() },
                                set: { model.setWarrantyEnd($0, for: device.id) }),
                            displayedComponents: .date
                        )
                        .labelsHidden()
                        .controlSize(.mini)
                        if device.warrantyEnd != nil {
                            AppButton("Clear", tone: .quiet) { model.setWarrantyEnd(nil, for: device.id) }
                                .font(.caption2)
                        }
                    }
                    if device.warranty.isKnown {
                        Text(device.warranty.title)
                            .font(.caption2)
                            .foregroundColor(device.warranty.needsAttention ? .orange : .secondary)
                    }
                    HStack(spacing: DesignToken.Spacing.small) {
                        Button {
                            showingQR = true
                        } label: {
                            Label("QR label", systemImage: "qrcode")
                        }
                        .controlSize(.small)
                        if let mac = device.mac {
                            Button {
                                wake(device, mac: mac)
                            } label: {
                                Label("Wake", systemImage: "power")
                            }
                            .controlSize(.small)
                            .help(String(localized: "Send a Wake-on-LAN magic packet to \(mac)"))
                        }
                    }
                    if let wakeStatus {
                        Text(wakeStatus)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .textSelection(.enabled)
                    }

                    if !device.serviceLabels.isEmpty {
                        SectionLabel("Advertised services")
                        ToolkitChips(items: device.serviceLabels)
                    }

                    if device.latencySamples.count > 1 {
                        SectionLabel("Latency")
                        LatencySparkline(samples: device.latencySamples)
                            .frame(height: 34)
                    }

                    let risks = DeviceRiskCatalog.findings(for: device.openPorts)
                    Divider()
                    HStack {
                        SectionLabel("Risks")
                        Spacer()
                        Text(
                            String(
                                format: String(localized: "score %lld"),
                                DeviceRiskCatalog.score(for: risks))
                        )
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(
                            DeviceRiskCatalog.score(for: risks) >= 80
                                ? .green : (risks.isEmpty ? .secondary : .orange))
                    }
                    if risks.isEmpty {
                        Text("No risky ports detected on the probed set.")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(risks) { risk in
                            VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                                HStack(spacing: DesignToken.Spacing.tight) {
                                    Circle()
                                        .fill(color(for: risk.severity))
                                        .frame(
                                            width: DesignToken.Layout.statusDot, height: DesignToken.Layout.statusDot)
                                    Text("\(risk.port)/tcp · \(risk.title)")
                                        .font(.caption2.weight(.medium))
                                    Spacer()
                                    Text(risk.severity.title)
                                        .font(DesignToken.Typography.badge)
                                        .foregroundColor(color(for: risk.severity))
                                }
                                Text(risk.advice)
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }

                    Divider()
                    SectionLabel("Open ports")
                    if device.openPorts.isEmpty {
                        Text("None of the probed ports answered.")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    } else {
                        portsFlow(device.openPorts)
                    }

                    Divider()
                    SectionLabel("Notes")
                    TextEditor(text: $notesDraft)
                        .font(.caption)
                        .frame(minHeight: 44, maxHeight: 64)
                        .scrollContentBackground(.hidden)
                        .background(
                            DesignToken.Surface.subtleFill,
                            in: RoundedRectangle(cornerRadius: DesignToken.Radius.badge)
                        )
                        .onChange(of: notesDraft) { value in
                            model.setNotes(value, for: device.id)
                        }

                    if !device.events.isEmpty {
                        Divider()
                        SectionLabel("History")
                        ForEach(device.events.suffix(5).reversed()) { event in
                            HStack(alignment: .top, spacing: DesignToken.Spacing.micro) {
                                Image(systemName: icon(for: event.kind))
                                    .font(DesignToken.Typography.captionSmall)
                                    .foregroundColor(.secondary)
                                    .frame(width: 10)
                                VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                                    Text(event.detail)
                                        .font(.caption2)
                                    Text(event.date.formatted(date: .abbreviated, time: .shortened))
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                            }
                        }
                    }

                    Divider()
                    Button(String(localized: "Forget this device"), role: .destructive) {
                        model.forget(device.id)
                    }
                    .buttonStyle(.borderless)
                    .font(.caption)
                } else {
                    Text("Select a device")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private func portsFlow(_ ports: [UInt16]) -> some View {
        // Simple wrapping rows of port chips, four per line.
        let rows = stride(from: 0, to: ports.count, by: 4).map {
            Array(ports[$0..<min($0 + 4, ports.count)])
        }
        return VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
            ForEach(rows, id: \.self) { row in
                HStack(spacing: DesignToken.Spacing.tight) {
                    ForEach(row, id: \.self) { port in
                        Text("\(port)")
                            .font(.caption2.monospacedDigit())
                            .padding(.horizontal, DesignToken.Spacing.tight)
                            .padding(.vertical, DesignToken.Spacing.hairline)
                            .background(DesignToken.Surface.controlFill, in: Capsule())
                    }
                }
            }
        }
    }

    private func color(for severity: DeviceRiskFinding.Severity) -> Color {
        switch severity {
        case .high: return .red
        case .medium: return .orange
        case .low: return .yellow
        case .info: return .secondary
        }
    }

    private func icon(for kind: DeviceShelfEvent.Kind) -> String {
        switch kind {
        case .joined: return "plus.circle"
        case .returned: return "arrow.uturn.left.circle"
        case .left: return "minus.circle"
        case .portsChanged: return "bolt.circle"
        }
    }

    private func syncDrafts() {
        aliasSaveTask?.cancel()
        aliasDraft = model.selectedDevice?.alias ?? ""
        notesDraft = model.selectedDevice?.notes ?? ""
        serialDraft = model.selectedDevice?.serialNumber ?? ""
        locationDraft = model.selectedDevice?.location ?? ""
        wakeStatus = nil
    }

    // MARK: - Asset register

    private func assetField(_ title: LocalizedStringKey, text: Binding<String>) -> some View {
        HStack(spacing: DesignToken.Spacing.micro) {
            Text(title).font(.caption2).foregroundColor(.secondary)
            Spacer()
            TextField("", text: text)
                .textFieldStyle(.roundedBorder)
                .font(.caption2)
                .frame(width: 150)
                .onSubmit { commitAssetFields() }
                .onChange(of: text.wrappedValue) { _ in commitAssetFields() }
        }
    }

    private func commitAssetFields() {
        guard let id = model.selectedID else { return }
        model.setSerial(serialDraft, for: id)
        model.setLocation(locationDraft, for: id)
    }

    private func wake(_ device: ShelfDevice, mac: String) {
        do {
            try WakeOnLAN.send(mac: mac)
            wakeStatus = String(format: String(localized: "Magic packet sent to %@"), mac)
        } catch {
            wakeStatus = error.localizedDescription
        }
    }

    private var qrSheet: some View {
        VStack(spacing: DesignToken.Spacing.medium) {
            if let device = model.selectedDevice, let tag = device.assetTag,
                let image = QRCode.image(for: DeviceShelfAsset.deepLink(for: tag), scale: 12)
            {
                Text(device.displayName).font(.headline)
                Image(nsImage: image)
                    .interpolation(.none)
                    .resizable()
                    .frame(width: 200, height: 200)
                Text(DeviceShelfAsset.deepLink(for: tag))
                    .font(.caption2.monospaced())
                    .textSelection(.enabled)
                Text(
                    "The code holds the asset tag, not the MAC address. Any Mac with LanFi opens this device from the shelf."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .frame(width: 260)
                HStack {
                    Button("Copy link") { copyLabelLink(tag) }
                    Button("Save PNG…") { saveLabelPNG(tag) }
                    Button("Close") { showingQR = false }
                }
            } else {
                Text("Select a device with an asset tag.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Button("Close") { showingQR = false }
            }
        }
        .appContentPadding()
        .frame(width: 320)
    }

    private func copyLabelLink(_ tag: String) {
        Clipboard.copy(DeviceShelfAsset.deepLink(for: tag))
    }

    private func saveLabelPNG(_ tag: String) {
        guard let data = DeviceLabelPDF.png(for: tag) else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "\(tag).png"
        panel.allowedContentTypes = [.png]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? data.write(to: url, options: .atomic)
    }

    private func exportLabels() {
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "lanfi-device-labels.pdf"
        panel.allowedContentTypes = [.pdf]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? DeviceLabelPDF.data(for: model.devices).write(to: url, options: .atomic)
    }

    /// Typing an alias writes the shelf JSON, so debounce it instead of
    /// rewriting the file on every keystroke.
    private func scheduleAliasSave() {
        guard let id = model.selectedID else { return }
        let value = aliasDraft
        aliasSaveTask?.cancel()
        aliasSaveTask = Task {
            try? await Task.sleep(nanoseconds: 600_000_000)
            guard !Task.isCancelled else { return }
            model.setAlias(value, for: id)
        }
    }

    private func commitAlias() {
        aliasSaveTask?.cancel()
        aliasSaveTask = nil
        guard let id = model.selectedID else { return }
        model.setAlias(aliasDraft, for: id)
    }

    // MARK: - Export

    private enum ExportKind {
        case csv, json
    }

    private func export(_ kind: ExportKind) {
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = kind == .csv ? "lanfi-devices.csv" : "lanfi-devices.json"
        panel.allowedContentTypes = kind == .csv ? [.commaSeparatedText] : [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let text = kind == .csv ? model.csv : model.json
        try? text.write(to: url, atomically: true, encoding: .utf8)
    }

    private func copyToPasteboard() {
        Clipboard.copy(model.csv)
    }
}

/// Tiny RTT trend for the shelf inspector.
struct LatencySparkline: View {
    let samples: [Double]

    var body: some View {
        GeometryReader { geo in
            let maxValue = max(samples.max() ?? 1, 1)
            let minValue = samples.min() ?? 0
            let span = max(maxValue - minValue, 0.1)
            Path { path in
                for (index, sample) in samples.enumerated() {
                    let x = geo.size.width * CGFloat(index) / CGFloat(max(samples.count - 1, 1))
                    let ratio = (sample - minValue) / span
                    let y = geo.size.height - CGFloat(ratio) * geo.size.height
                    if index == 0 {
                        path.move(to: CGPoint(x: x, y: y))
                    } else {
                        path.addLine(to: CGPoint(x: x, y: y))
                    }
                }
            }
            .stroke(Color.accentColor, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round))
        }
        .background(
            DesignToken.Surface.subtleFill,
            in: RoundedRectangle(cornerRadius: DesignToken.Radius.badge))
    }
}
