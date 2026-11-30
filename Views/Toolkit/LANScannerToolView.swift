import LanFiCore
import AppKit
import SwiftUI

struct LANScannerToolView: View {
    @ObservedObject var model: LANScannerToolModel
    @State private var selectedID: String?
    @State private var showingDiscover = false
    @State private var serviceDetails: [String: [UInt16: String]] = [:]
    @State private var detectingDeviceID: String?
    @State private var terminalError: String?
    @State private var showingSwitchLookup = false
    @AppStorage(AppSettingsKey.lanScannerTab.rawValue) private var tabRaw = 0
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
                    sections: [
                        .init(
                            id: "lan",
                            title: nil,
                            items: [
                                .init(id: "0", title: "Scan", icon: "dot.radiowaves.left.and.right"),
                                .init(id: "1", title: "Devices", icon: "square.stack.3d.up"),
                            ])
                    ],
                    selection: tabSelection,
                    showsGroupTitles: false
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
            LocalNetworkAccess.request()
            applyPendingShelfLink()
        }
        .onReceive(NotificationCenter.default.publisher(for: .lanfiSelectShelfDevice)) { _ in
            applyPendingShelfLink()
        }
        .onChange(of: model.result) { result in
            // A new scan replaces the device list, so cached service banners
            // from the previous scan would belong to stale IPs.
            serviceDetails.removeAll()
            if selectedID == nil
                || result?.devices.contains(where: { $0.id == selectedID }) != true
            {
                selectedID = result?.devices.first?.id
            }
            if let result {
                shelf.merge(result)
            }
        }
        .sheet(isPresented: $showingDiscover) {
            LiveClientDiscoveryView()
        }
        .sheet(isPresented: $showingSwitchLookup) {
            SwitchPortLookupView(
                device: selectedDevice, gateway: model.result?.gateway
            ) { path, inventory, host in
                model.applySwitchPath(path, inventory: inventory, host: host)
            }
        }
    }

    /// A `lanfi://device/<tag>` link (from a printed QR label) opens the shelf
    /// on that device.
    private func applyPendingShelfLink() {
        guard let tag = DeviceShelfLink.pendingTag else { return }
        DeviceShelfLink.pendingTag = nil
        tabRaw = 1
        if let device = shelf.device(assetTag: tag) {
            shelf.selectedID = device.id
        }
    }

    private var scanContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                controls
                if let error = model.errorMessage {
                    ToolkitErrorBanner(message: error)
                }
                if let terminalError {
                    ToolkitErrorBanner(message: terminalError)
                }
                if !model.newMACs.isEmpty {
                    newDevicesBanner
                }
                if let result = model.result {
                    summary(result)
                    trustSummary
                    HStack(alignment: .top, spacing: 14) {
                        devicesTable(result)
                        inspector(result)
                            .frame(width: 240)
                    }
                } else if !model.isScanning {
                    ToolkitEmptyState(
                        icon: "desktopcomputer",
                        title: "Find the devices on this network",
                        message:
                            "ARP plus a fast ICMP sweep, TCP probes, Bonjour, SSDP/UPnP and reverse DNS. LanFi fills in names, models, services and roles, not just addresses. Network Guard remembers known devices and flags new ones."
                    )
                }
            }
            .appContentPadding()
        }
    }

    private var controls: some View {
        ToolkitCard {
            HStack(spacing: 10) {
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

    private var statusText: String {
        if model.isScanning { return String(localized: "Scanning…") }
        guard let result = model.result else { return String(localized: "Ready") }
        let open = result.devices.reduce(0) { $0 + $1.openPorts.count }
        return String(
            format: String(localized: "%lld devices · %lld open ports"),
            result.devices.count, open)
    }

    private var statusTone: StatusTone {
        if model.isScanning { return .running }
        guard let result = model.result else { return .neutral }
        return result.devices.isEmpty ? .warning : .good
    }

    private var newDevicesBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "bell.badge.fill")
                .foregroundColor(.orange)
            Text(
                String(
                    format: String(localized: "%lld new devices since the last guarded scan"),
                    model.newMACs.count)
            )
            .font(.caption)
            Spacer()
        }
        .padding(DesignToken.Spacing.compact)
        .background(
            DesignToken.Surface.warningFill,
            in: RoundedRectangle(cornerRadius: DesignToken.Radius.control))
    }

    private func summary(_ result: LANScanResult) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 20) {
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
                    HStack(spacing: 8) {
                        Image(systemName: unverified > 0 ? "shield.lefthalf.filled" : "questionmark.circle")
                            .foregroundColor(.orange)
                        VStack(alignment: .leading, spacing: 2) {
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

    private var localNetworkGate: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "lock.shield.fill")
                    .foregroundColor(.orange)
                Text("Local Network access is off")
                    .font(.caption.weight(.semibold))
            }
            Text(
                "macOS hides the ARP table, vendor names and host names without this permission, so the sweep can only return bare addresses. Allow LanFi under Privacy & Security → Local Network, then rescan."
            )
            .font(.caption2)
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                AppButton("Open Settings") { LocalNetworkAccess.openSettings() }
                AppButton("Request access") { LocalNetworkAccess.request() }
                AppButton("Rescan", tone: .primary, isEnabled: !model.isScanning) { model.scan() }
            }
        }
        .padding(DesignToken.Spacing.compact)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            DesignToken.Surface.warningFill,
            in: RoundedRectangle(cornerRadius: DesignToken.Radius.control))
    }

    private func devicesTable(_ result: LANScanResult) -> some View {
        ToolkitCard(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    SectionLabel("Devices")
                    Spacer()
                    Text(result.subnet)
                        .font(.caption2.monospaced())
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, DesignToken.Spacing.card)
                .padding(.top, DesignToken.Spacing.medium)
                .padding(.bottom, DesignToken.Spacing.small)

                AppTable(
                    columns: lanColumns, rows: result.devices, initialKey: "ip",
                    selection: $selectedID
                )
                .frame(height: ToolkitTableHeight.rows(result.devices.count, row: 26))
                .contextMenu {
                    if let device = result.devices.first(where: { $0.id == selectedID }) {
                        Button("Copy name") { copyText(device.displayName) }
                        Button("Copy IP address") { copyText(device.ip) }
                        Button("Copy details") { copyText(scanDetails(device, subnet: result.subnet)) }
                        if let mac = device.mac {
                            Button("Copy MAC address") { copyText(mac) }
                        }
                        if model.guardEnabled {
                            Divider()
                            if model.isAuthorized(device) {
                                Button("Trusted device") {}.disabled(true)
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
    private var selectedDevice: LANDevice? {
        model.devices.first { $0.id == selectedID } ?? model.devices.first
    }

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
            HStack(spacing: 6) {
                if device.isGateway {
                    Image(systemName: "wifi.router")
                        .font(.caption2)
                        .foregroundColor(.accentColor)
                }
                Text(device.displayName)
                    .font(.caption)
                    .lineLimit(1)
                if device.isNew {
                    Text("NEW")
                        .font(.system(size: 8, weight: .bold))
                        .padding(.horizontal, DesignToken.Spacing.tight)
                        .background(DesignToken.Surface.tintFill(AppPalette.warning), in: Capsule())
                }
            }
        case "hostname":
            Text(device.hostname ?? "—")
                .font(.caption)
                .foregroundColor(.secondary)
                .lineLimit(1)
        case "ip":
            Text(device.ip)
                .font(.caption.monospaced())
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
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(text, forType: .string)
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
        let device = result.devices.first { $0.id == selectedID } ?? result.devices.first
        return ToolkitCard {
            VStack(alignment: .leading, spacing: 9) {
                SectionLabel("Device")
                if let device {
                    Text(device.displayName)
                        .font(.headline)
                    Text(device.ip)
                        .font(.caption.monospaced())
                        .foregroundColor(.secondary)
                    if device.isGateway {
                        Text("Gateway")
                            .font(.caption2)
                            .padding(.horizontal, DesignToken.Spacing.tight)
                            .padding(.vertical, 2)
                            .background(DesignToken.Surface.selectionFill, in: Capsule())
                    }
                    if device.isThisMac {
                        Text("This Mac")
                            .font(.caption2)
                            .padding(.horizontal, DesignToken.Spacing.tight)
                            .padding(.vertical, 2)
                            .background(DesignToken.Surface.tintFill(AppPalette.ok), in: Capsule())
                    }
                    Divider()
                    inspectorRow(
                        device.kindIsInferred ? "Kind · inferred" : "Kind", device.kindLabel)
                    inspectorRow("Manufacturer", device.makeLabel)
                    if let model = device.model, !model.isEmpty {
                        inspectorRow("Model", model)
                    }
                    if let version = device.version, !version.isEmpty {
                        inspectorRow("Version", version)
                    }
                    if let role = device.deviceType, !role.isEmpty {
                        inspectorRow("Role", role)
                    }
                    if let serial = device.serialNumber, !serial.isEmpty {
                        inspectorRow("Serial", serial)
                    }
                    inspectorRow("Hostname", device.hostname ?? "—")
                    inspectorRow("MAC", device.mac ?? "—")
                    inspectorRow("Network", result.subnet)
                    inspectorRow("Gateway", device.isGateway ? String(localized: "Yes") : "—")
                    inspectorRow(
                        "Latency", ToolkitFormat.milliseconds(device.latencyMilliseconds))
                    if model.guardEnabled {
                        Divider()
                        HStack(spacing: 6) {
                            Image(
                                systemName: model.isAuthorized(device)
                                    ? "checkmark.shield.fill" : "shield.lefthalf.filled"
                            )
                            .font(.caption2)
                            .foregroundColor(model.isAuthorized(device) ? AppPalette.ok : .orange)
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
                            VStack(alignment: .leading, spacing: 1) {
                                HStack {
                                    Text("\(port)/tcp")
                                        .font(.caption.monospacedDigit())
                                    Text(PortServices.name(for: port) ?? "")
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                    Spacer()
                                }
                                if let detail = serviceDetails[device.id]?[port] ?? device.banners[port] {
                                    Text(detail)
                                        .font(.caption2.monospaced())
                                        .foregroundColor(.secondary)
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
                        inspectorRow("Port", entry.portLabel)
                        if let vlan = entry.vlan {
                            inspectorRow("VLAN", vlanLabel(vlan, in: inventory))
                        }
                        if let uplink = inventory.uplinkDescription(for: entry) {
                            inspectorRow("Uplink", uplink)
                        }
                        if let path = model.switchPath, path.steps.count > 1 {
                            inspectorRow("Path", path.text)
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
                    "Locate on switch…", systemImage: "switch.2", tone: .quiet
                ) {
                    showingSwitchLookup = true
                }
                Divider()
                AppButton(
                    "Discover Wi-Fi clients…", systemImage: "person.3", tone: .quiet
                ) {
                    showingDiscover = true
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

    private func inspectorRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.caption2)
                .foregroundColor(.secondary)
            Spacer()
            Text(value)
                .font(.caption.monospaced())
                .lineLimit(2)
                .multilineTextAlignment(.trailing)
        }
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
            serviceDetails[device.id] = detected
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
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(lines.joined(separator: "\n"), forType: .string)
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
