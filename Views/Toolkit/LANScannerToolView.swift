import LanFiCore
import AppKit
import SwiftUI

struct LANScannerToolView: View {
    @ObservedObject var model: LANScannerToolModel
    @ObservedObject var toolkit: ToolkitViewModel
    @State private var detectingDeviceID: String?
    @State private var terminalError: String?
    @AppStorage(AppSettingsKey.lanScannerTab.rawValue) private var storedTab = 0

    private var presentation: LANScannerPresentation { model.presentation }

    private var tabRaw: Int {
        get {
            switch toolkit.currentSubroute {
            case "devices": return 1
            case "scan": return 0
            default: return storedTab == 1 ? 1 : 0
            }
        }
        nonmutating set {
            storedTab = newValue
            toolkit.select(.lanScanner, subroute: newValue == 1 ? "devices" : "scan")
        }
    }
    @StateObject private var shelf = DeviceShelfViewModel()

    private var tabSelection: Binding<String> {
        Binding(
            get: { String(tabRaw) },
            set: { tabRaw = Int($0) ?? tabRaw })
    }

    var body: some View {
        VStack(spacing: 0) {
            ToolkitHeaderBar {
                AppTabBar(
                    items: [
                        .init(id: "0", title: "Scan", icon: "dot.radiowaves.left.and.right"),
                        .init(id: "1", title: "Devices", icon: "square.stack.3d.up"),
                    ],
                    selection: tabSelection
                )
                Text(
                    "The shelf keeps every device, its name, ports, availability and history across scans."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineLimit(1)
            }

            if tabRaw == 0 {
                scanContent
            } else {
                DeviceShelfView(model: shelf, onScanRequested: { tabRaw = 0 })
            }
        }
        .onAppear {
            if toolkit.currentSubroute == nil { toolkit.setSubroute(tabRaw == 1 ? "devices" : "scan") }
            #if DEBUG
                if DemoData.isEnabled { return }
            #endif
            LocalNetworkAccess.request()
            applyPendingShelfLink()
        }
        .onReceive(NotificationCenter.default.publisher(for: .lanfiSelectShelfDevice)) { _ in
            applyPendingShelfLink()
        }
        .onChange(of: model.result) { result in
            // The model clears old service details and reconciles the stable
            // selection. The shelf gets the same saved fixture scan.
            if let result {
                shelf.merge(result)
            }
        }
        .sheet(
            item: Binding(
                get: { model.activeSheet },
                set: { if $0 == nil { model.closeSheet() } })
        ) { sheet in
            switch sheet {
            case .discover:
                LiveClientDiscoveryView()
            case .switchLookup(let device):
                SwitchPortLookupView(
                    device: device, gateway: model.result?.gateway
                ) { path, inventory, host in
                    model.applySwitchPath(path, inventory: inventory, host: host)
                }
            }
        }
    }

    /// A `lanfi://device/<tag>` link (from a printed QR label) opens the shelf
    /// on that device.
    private func applyPendingShelfLink() {
        guard let tag = DeviceShelfLink.pendingTag else { return }
        DeviceShelfLink.pendingTag = nil
        tabRaw = 1
        shelf.reveal(assetTag: tag)
    }

    /// Moves from the selected scan row to the same saved shelf entry.
    private func openOnShelf(_ device: LANDevice) {
        shelf.reveal(device)
        tabRaw = 1
    }

    private var scanContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                controls
                if let error = model.errorMessage {
                    ToolkitErrorBanner(message: error)
                }
                if let terminalError {
                    ToolkitErrorBanner(message: terminalError)
                }
                if let savedError = presentation.savedError {
                    ToolkitErrorBanner(message: savedError)
                }
                if !model.newMACs.isEmpty {
                    newDevicesBanner
                }
                if presentation.showsPreviousResult {
                    AppBanner(
                        Text("The rows below are the previous result while the current scan is not finished."),
                        tone: .warning, icon: "clock.arrow.circlepath")
                }
                if let result = model.result {
                    if !result.devices.isEmpty {
                        summary(result)
                        isolationCard(result)
                        trustSummary
                        HStack(alignment: .top, spacing: DesignToken.Spacing.card) {
                            devicesTable(result)
                            inspector(result)
                                .frame(width: 240)
                        }
                    } else {
                        emptyResult(result)
                    }
                } else if model.isScanning {
                    ToolkitCard {
                        HStack(spacing: DesignToken.Spacing.small) {
                            ProgressView().controlSize(.small)
                            Text("Scanning the network…")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                } else {
                    ToolkitEmptyState(
                        icon: "desktopcomputer",
                        title: "Find the devices on this network",
                        message:
                            "ARP plus a fast ICMP sweep, TCP probes, Bonjour, SSDP/UPnP and reverse DNS. LanFi fills in names, models, services and roles, not just addresses. Network Guard remembers known devices and flags new ones."
                    )
                }
                if presentation.showsSavedResult, let savedSummary = presentation.savedSummary {
                    savedScanCard(savedSummary)
                }
            }
            .appContentPadding()
        }
    }

    private var controls: some View {
        ToolkitCard {
            HStack(spacing: DesignToken.Spacing.compact) {
                if model.isScanning {
                    AppButton("Stop", tone: .secondary) { model.stop() }
                } else {
                    AppButton("Scan", tone: .primary) { model.scan() }
                }
                Toggle("Guard this network", isOn: $model.guardEnabled)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                Text(model.selectedSubnet)
                    .font(.caption.monospaced())
                    .foregroundColor(.secondary)
                Spacer()
                AppButton("Copy", tone: .secondary) { copy() }
                    .disabled(model.devices.isEmpty)
                AppButton("Clear", tone: .quiet) { model.clear() }
                    .disabled(model.result == nil)
                StatusPill(text: statusText, tone: statusTone)
            }
        }
    }

    private var statusText: String { presentation.statusText }

    private var statusTone: StatusTone {
        switch presentation.phase {
        case .scanning: return .running
        case .failed: return .bad
        case .idle: return .neutral
        case .empty: return .warning
        case .loaded: return .good
        }
    }

    private func emptyResult(_ result: LANScanResult) -> some View {
        ToolkitCard {
            ToolkitEmptyState(
                icon: "wifi.slash",
                title: "No devices answered",
                message:
                    "The scan finished but returned no devices. Check Local Network access and that this Mac is connected to the network."
            )
            if let line = presentation.contextLine {
                Text(line)
                    .font(.caption2.monospaced())
                    .foregroundColor(.secondary)
                    .textSelection(.enabled)
            }
        }
    }

    private func savedScanCard(_ summary: String) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                SectionLabel("Last saved scan")
                Text(summary)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .textSelection(.enabled)
                Text("This saved result is separate from the scan above and keeps its own time and subnet.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
    }

    private var newDevicesBanner: some View {
        AppBanner(
            Text(
                String(
                    format: String(localized: "%lld new devices since the last guarded scan"),
                    model.newMACs.count)
            ),
            tone: .warning,
            icon: "bell.badge.fill"
        )
    }

    private func summary(_ result: LANScanResult) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                if let line = presentation.contextLine {
                    Text(line)
                        .font(.caption2.monospaced())
                        .foregroundColor(.secondary)
                        .textSelection(.enabled)
                }
                HStack(spacing: DesignToken.Spacing.sheet) {
                    ToolkitMetric(title: "Devices", value: "\(result.devices.count)")
                    ToolkitMetric(
                        title: "Open ports",
                        value: "\(result.devices.reduce(0) { $0 + $1.openPorts.count })")
                    ToolkitMetric(
                        title: "Identified",
                        value:
                            "\(result.devices.filter { $0.hostname != nil || $0.model != nil || !$0.services.isEmpty }.count)"
                    )
                    ToolkitMetric(
                        title: "Gateway",
                        value: result.gateway ?? "—")
                    ToolkitMetric(title: "Interface", value: result.interfaceName)
                    Spacer()
                }
                if result.localNetworkAccessLikelyDenied || result.devices.contains(where: { $0.mac == nil }) {
                    localNetworkGate
                }
            }
        }
    }

    /// What the inventory baseline has to say: devices the user has not trusted
    /// yet and known devices that this scan did not return.
    @ViewBuilder
    private var trustSummary: some View {
        if model.guardEnabled, model.result != nil {
            let unverified = model.unverifiedDevices.count
            let missing = model.missingDevices.count
            if unverified > 0 || missing > 0 {
                ToolkitCard {
                    HStack(spacing: DesignToken.Spacing.small) {
                        Image(systemName: unverified > 0 ? "shield.lefthalf.filled" : "questionmark.circle")
                            .foregroundColor(AppPalette.warning)
                        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                            if unverified > 0 {
                                Text(
                                    String(
                                        format: String(localized: "%lld devices not yet trusted"),
                                        unverified)
                                )
                                .font(.caption)
                            }
                            if missing > 0 {
                                Text(
                                    String(
                                        format: String(
                                            localized: "%lld known devices were not seen in this scan"),
                                        missing)
                                )
                                .font(.caption)
                                .foregroundColor(.secondary)
                            }
                        }
                        Spacer()
                        if unverified > 0 {
                            AppButton("Trust all devices", tone: .quiet) { model.authorizeAll() }
                        }
                    }
                }
            }
        }
    }

    /// G2: whether another client answers this Mac. This is measured from the
    /// client side, so it says what isolation does, not what a setting says.
    private func isolationCard(_ result: LANScanResult) -> some View {
        let report = GuestIsolationAudit.evaluate(scan: result)
        return ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack {
                    SectionLabel("Guest isolation check")
                    Spacer()
                    StatusPill(
                        text: isolationTitle(report.verdict),
                        tone: isolationTone(report.verdict))
                }
                Text(isolationDetail(report))
                    .font(.caption)
                    .fixedSize(horizontal: false, vertical: true)
                if !report.openPortPeers.isEmpty {
                    Text(
                        String(
                            format: String(localized: "%lld clients have open ports: %@"),
                            report.openPortPeers.count,
                            report.openPortPeers.map {
                                "\($0.ip) (\($0.ports.map(String.init).joined(separator: ", "))) }"
                            }
                            .joined(separator: " · "))
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                Text(
                    "Measured from this Mac, not from the access point settings. On a guest network, this is the test that matters."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
            }
        }
    }

    private func isolationTitle(_ verdict: GuestIsolationReport.Verdict) -> String {
        switch verdict {
        case .reachable: return String(localized: "Other clients reachable")
        case .isolated: return String(localized: "Isolated")
        case .unknown: return String(localized: "Unknown")
        }
    }

    private func isolationTone(_ verdict: GuestIsolationReport.Verdict) -> StatusTone {
        switch verdict {
        case .reachable: return .warning
        case .isolated: return .good
        case .unknown: return .neutral
        }
    }

    private func isolationDetail(_ report: GuestIsolationReport) -> String {
        switch report.verdict {
        case .reachable:
            var text = String(
                format: String(
                    localized:
                        "%lld other clients answered this Mac on %@, so client isolation is not blocking them."
                ), report.peerCount, report.subnet)
            if report.multicastPeerCount > 0 {
                text +=
                    " "
                    + String(
                        format: String(
                            localized:
                                "%lld of them send Bonjour, so multicast passes between clients."
                        ), report.multicastPeerCount)
            }
            return text
        case .isolated:
            return String(
                localized:
                    "Only the gateway answered. That matches client isolation, but a quiet network looks the same from one scan."
            )
        case .unknown:
            return String(
                localized: "The ARP table was empty, so isolation cannot be judged.")
        }
    }

    private var localNetworkGate: some View {
        AppBanner(
            Text(
                "An empty ARP table usually means macOS is hiding it. Without this permission the sweep can only return bare addresses. Allow LanFi under Privacy & Security → Local Network, then rescan."
            ),
            title: Text("Local Network access may be off"),
            tone: .warning,
            icon: "lock.shield.fill",
            actions: {
                HStack(spacing: DesignToken.Spacing.small) {
                    AppButton("Open Settings") { LocalNetworkAccess.openSettings() }
                    AppButton("Request access") { LocalNetworkAccess.request() }
                    AppButton("Rescan", tone: .primary, isEnabled: !model.isScanning) {
                        model.scan()
                    }
                }
            }
        )
    }

    private func devicesTable(_ result: LANScanResult) -> some View {
        ToolkitCard(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    SectionLabel("Devices")
                    Spacer()
                    Text(
                        "\(result.interfaceName) · \(result.subnet) · \(result.scannedAt.formatted(date: .abbreviated, time: .shortened))"
                    )
                    .font(.caption2.monospaced())
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .textSelection(.enabled)
                    .help(
                        "\(result.interfaceName) · \(result.subnet) · \(result.scannedAt.formatted(date: .abbreviated, time: .shortened))"
                    )
                }
                .padding(.horizontal, DesignToken.Spacing.card)
                .padding(.top, DesignToken.Spacing.medium)
                .padding(.bottom, DesignToken.Spacing.small)

                AppTable(
                    columns: lanColumns, rows: result.devices, initialKey: "ip",
                    selection: Binding(
                        get: { model.selectedID },
                        set: { model.select($0) }),
                    copyText: { scanDetails($0, subnet: result.subnet) }
                )
                .frame(height: ToolkitTableHeight.rows(result.devices.count, row: 26))
                .contextMenu {
                    if let device = model.selectedDevice {
                        Button("Copy name") { copyText(device.displayName) }
                        Button("Copy IP address") { copyText(device.ip) }
                        Button("Copy details") { copyText(scanDetails(device, subnet: result.subnet)) }
                        if let mac = device.mac {
                            Button("Copy MAC address") { copyText(mac) }
                        }
                        if model.guardEnabled {
                            Divider()
                            if model.isAuthorized(device) {
                                Label("Trusted device", systemImage: "checkmark.shield")
                            } else {
                                Button("Trust this device") { model.authorize(device) }
                            }
                        }
                        if let port = model.switchPort(for: device) {
                            Button("Copy switch port") {
                                copyText(
                                    [port.portLabel, port.vlan.map { "VLAN \($0)" }]
                                        .compactMap { $0 }.joined(separator: " · "))
                            }
                        }
                        if let launch = SSHLaunchCommand(device: device) {
                            Divider()
                            Button("Open SSH session") {
                                Task {
                                    let result = await TerminalLauncher.open(
                                        command: launch.command)
                                    if !result.succeeded { terminalError = result.message }
                                }
                            }
                            Button("Copy SSH command") { copyText(launch.command) }
                        }
                    }
                }
            }
        }
    }

    /// Columns come from `LANSort`, so the table header and the sort values
    /// stay one list; only the cell drawing lives here.
    private var selectedDevice: LANDevice? { model.selectedDevice }

    private var lanColumns: [AppTableColumn<LANDevice>] {
        LANSort.columns.map { column in
            AppTableColumn(
                id: column.id, title: column.title, minWidth: lanMinWidth(column.id),
                value: column.value
            ) { device in
                lanCell(device, id: column.id)
            }
        }
    }

    private func lanMinWidth(_ id: String) -> CGFloat {
        switch id {
        case "device": return 170
        case "hostname": return 120
        case "ip": return 110
        case "type": return 90
        case "make": return 140
        case "services": return 120
        case "openPorts": return 100
        default: return 70
        }
    }

    @ViewBuilder
    private func lanCell(_ device: LANDevice, id: String) -> some View {
        switch id {
        case "device":
            HStack(spacing: DesignToken.Spacing.micro) {
                if device.isGateway {
                    Image(systemName: "wifi.router")
                        .font(.caption2)
                        .foregroundColor(.accentColor)
                }
                Text(device.displayName)
                    .font(.caption)
                    .lineLimit(1)
                if device.isNew {
                    AppBadge(
                        text: String(localized: "NEW"), color: AppPalette.warning, style: .pill)
                }
            }
        case "hostname":
            Text(device.hostname ?? "—")
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)
                .help(device.hostname ?? "—")
                .textSelection(.enabled)
        case "ip":
            Text(device.ip)
                .font(.caption.monospaced())
                .help(device.ip)
                .textSelection(.enabled)
        case "type":
            Text(device.kindLabel)
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)
        case "make":
            Text(
                [device.makeLabel, device.model]
                    .compactMap { $0 }
                    .filter { !$0.isEmpty && $0 != "—" }
                    .joined(separator: " · ")
            )
            .font(.caption)
            .foregroundColor(.secondary)
            .lineLimit(1)
        case "services":
            Text(
                device.serviceSummary.isEmpty
                    ? "—"
                    : device.serviceSummary.prefix(2).joined(separator: ", ")
            )
            .font(.caption2)
            .foregroundColor(.secondary)
            .lineLimit(1)
        case "openPorts":
            Text(
                device.openPorts.isEmpty
                    ? "—"
                    : device.openPorts.prefix(4).map(String.init).joined(separator: ",")
            )
            .font(.caption2.monospacedDigit())
        default:
            Text(ToolkitFormat.milliseconds(device.latencyMilliseconds))
                .font(.caption.monospacedDigit())
                .foregroundColor(.secondary)
        }
    }

    private func copyText(_ text: String) {
        Clipboard.copy(text)
    }

    private func scanDetails(_ device: LANDevice, subnet: String) -> String {
        [
            device.displayName,
            "IP: \(device.ip)",
            "Hostname: \(device.hostname ?? "—")",
            "MAC: \(device.mac ?? "—")",
            "Type: \(device.kindLabel)",
            "Make/model: \(device.makeLabel) \(device.model ?? "")",
            "Version: \(device.version ?? "—")",
            "Services: \(device.serviceSummary.joined(separator: ", "))",
            "Open ports: \(device.openPorts.map(String.init).joined(separator: ", "))",
            "Network: \(subnet)",
        ].joined(separator: "\n")
    }

    private func inspector(_ result: LANScanResult) -> some View {
        let device = selectedDevice
        return ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                SectionLabel("Device")
                if let device {
                    Text(device.displayName)
                        .font(Theme.Typography.cardTitle)
                    Text(device.ip)
                        .font(.caption.monospaced())
                        .foregroundColor(.secondary)
                        .textSelection(.enabled)
                    if device.isGateway {
                        AppBadge(
                            text: String(localized: "Gateway"), color: .accentColor, style: .pill,
                            labelColor: .primary)
                    }
                    if device.isThisMac {
                        AppBadge(
                            text: String(localized: "This Mac"), color: AppPalette.ok, style: .pill,
                            labelColor: .primary)
                    }
                    Divider()
                    InspectorRow(
                        device.kindIsInferred ? "Kind · inferred" : "Kind", device.kindLabel)
                    InspectorRow("Manufacturer", device.makeLabel)
                    if let model = device.model, !model.isEmpty {
                        InspectorRow("Model", model)
                    }
                    if let version = device.version, !version.isEmpty {
                        InspectorRow("Version", version)
                    }
                    if let role = device.deviceType, !role.isEmpty {
                        InspectorRow("Role", role)
                    }
                    if let serial = device.serialNumber, !serial.isEmpty {
                        InspectorRow("Serial", serial)
                    }
                    InspectorRow("Hostname", device.hostname ?? "—")
                    InspectorRow("MAC", device.mac ?? "—")
                    InspectorRow("Network", result.subnet)
                    InspectorRow("Gateway", device.isGateway ? String(localized: "Yes") : "—")
                    InspectorRow(
                        "Latency", ToolkitFormat.milliseconds(device.latencyMilliseconds))
                    if model.guardEnabled {
                        Divider()
                        HStack(spacing: DesignToken.Spacing.micro) {
                            Image(
                                systemName: model.isAuthorized(device)
                                    ? "checkmark.shield.fill" : "shield.lefthalf.filled"
                            )
                            .font(.caption2)
                            .foregroundColor(model.isAuthorized(device) ? AppPalette.ok : AppPalette.warning)
                            Text(
                                model.isAuthorized(device)
                                    ? "Trusted device" : "Not verified yet"
                            )
                            .font(.caption2)
                            Spacer()
                            if !model.isAuthorized(device) {
                                AppButton("Trust", tone: .quiet) { model.authorize(device) }
                            }
                        }
                    }
                    if !device.serviceSummary.isEmpty {
                        Divider()
                        SectionLabel("Advertised services")
                        ToolkitChips(items: device.serviceSummary)
                    }
                    Divider()
                    SectionLabel("Open ports")
                    if device.openPorts.isEmpty {
                        Text("None of the probed ports answered.")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    } else {
                        ForEach(device.openPorts, id: \.self) { port in
                            VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                                HStack {
                                    Text("\(port)/tcp")
                                        .font(.caption.monospacedDigit())
                                    Text(PortServices.name(for: port) ?? "")
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                    Spacer()
                                }
                                if let detail = model.detail(for: device, port: port) {
                                    Text(detail)
                                        .font(.caption2.monospaced())
                                        .foregroundColor(.secondary)
                                        .textSelection(.enabled)
                                }
                            }
                        }
                        if !device.openPorts.isEmpty {
                            AppButton(
                                "Detect versions", systemImage: "tag", tone: .quiet,
                                isBusy: detectingDeviceID == device.id,
                                isEnabled: detectingDeviceID == nil
                            ) {
                                detectVersions(for: device)
                            }
                        }
                    }
                } else {
                    Text("Select a device")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                if let device, let inventory = model.switchInventory {
                    Divider()
                    SectionLabel("Switch")
                    if let entry = model.switchPort(for: device) {
                        InspectorRow("Port", entry.portLabel)
                        if let vlan = entry.vlan {
                            InspectorRow("VLAN", vlanLabel(vlan, in: inventory))
                        }
                        if let uplink = inventory.uplinkDescription(for: entry) {
                            InspectorRow("Uplink", uplink)
                        }
                        if let path = model.switchPath, path.steps.count > 1 {
                            InspectorRow("Path", path.text)
                        }
                    } else if let host = model.switchHost {
                        Text(
                            String(
                                format: String(
                                    localized:
                                        "Not in the forwarding table of %@. It may be behind another switch or silent right now."
                                ), host)
                        )
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Divider()
                AppButton(
                    "Show on shelf", systemImage: "square.stack.3d.up", tone: .quiet
                ) {
                    if let device { openOnShelf(device) }
                }
                .disabled(device == nil)
                Divider()
                AppButton(
                    "Locate on switch…", systemImage: "switch.2", tone: .quiet
                ) {
                    model.openSwitchLookup()
                }
                .disabled(device == nil)
                Divider()
                AppButton(
                    "Discover Wi-Fi clients…", systemImage: "person.3", tone: .quiet
                ) {
                    model.openDiscover()
                }
                Text("Frame-level Wi-Fi clients use monitor capture; this scanner uses ARP, Bonjour and TCP.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
    }

    private func vlanLabel(_ vlan: Int, in inventory: SwitchInventory) -> String {
        guard let name = inventory.bridge.vlanName(vlan) else { return "\(vlan)" }
        return "\(vlan) · \(name)"
    }

    private func detectVersions(for device: LANDevice) {
        guard detectingDeviceID == nil else { return }
        detectingDeviceID = device.id
        let ports = device.openPorts
        Task {
            var detected: [UInt16: String] = [:]
            await withTaskGroup(of: (UInt16, String?).self) { group in
                for port in ports {
                    group.addTask {
                        let banner = await ServiceBannerProbe().probe(
                            host: device.ip, port: port)
                        return (port, banner)
                    }
                }
                for await (port, banner) in group {
                    if let banner { detected[port] = banner }
                }
            }
            model.setServiceDetails(detected, for: device.id)
            detectingDeviceID = nil
        }
    }

    private func copy() {
        guard let result = model.result else { return }
        var lines = ["LanFi LAN scan \(result.subnet) · \(result.interfaceName)", ""]
        for device in result.devices {
            lines.append(
                "\(device.ip)\t\(device.mac ?? "-")\t\(device.hostname ?? "-")\t\(device.makeLabel)\t\(device.model ?? "-")\t\(device.versionLabel)\t\(device.kindLabel)\t\(device.serviceSummary.joined(separator: "|"))\t\(device.openPorts.map(String.init).joined(separator: ","))"
            )
        }
        Clipboard.copy(lines: lines)
    }
}

private enum LANSort {
    static let columns: [SortColumn<LANDevice>] = [
        SortColumn(id: "device", title: String(localized: "Device")) { .text($0.displayName) },
        SortColumn(id: "hostname", title: String(localized: "Hostname")) { .text($0.hostname) },
        SortColumn(id: "ip", title: String(localized: "IP")) { .text($0.ip) },
        SortColumn(id: "type", title: String(localized: "Type")) { .text($0.kindLabel) },
        SortColumn(id: "make", title: String(localized: "Make / model")) {
            .text([$0.makeLabel, $0.model].compactMap { $0 }.joined(separator: " "))
        },
        SortColumn(id: "services", title: String(localized: "Services")) {
            .number($0.serviceSummary.count)
        },
        SortColumn(id: "openPorts", title: String(localized: "Open ports")) {
            .number($0.openPorts.count)
        },
        SortColumn(id: "latency", title: String(localized: "Latency")) {
            .number($0.latencyMilliseconds)
        },
    ]
}
