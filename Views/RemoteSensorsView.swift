import SwiftUI
import LanFiCore

struct RemoteSensorsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var sensors: [RemoteSensor]
    @State private var selectedID: UUID?
    @State private var results: [RemoteNetwork] = []
    @State private var isScanning = false
    @State private var errorMessage: String?
    @State private var showingEditor = false
    @State private var editingSensor: RemoteSensor?
    @State private var autoRefresh = false
    @State private var showingRemoteCapture = false
    @State private var showingMultiCapture = false
    @State private var showingDiscovery = false
    @State private var showingDeleteConfirm = false

    private let store = RemoteSensorStore()
    private let embedded: Bool

    init(embedded: Bool = false) {
        self.embedded = embedded
        let loaded = RemoteSensorStore().sensors()
        _sensors = State(initialValue: loaded)
        _selectedID = State(initialValue: loaded.first?.id)
    }

    private var selected: RemoteSensor? {
        sensors.first { $0.id == selectedID }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                    Text("Remote sensors")
                        .font(Theme.Typography.heading)
                    Text("Run a scan on another Mac over SSH. Key-based login is required.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                if !embedded {
                    AppButton("Close", tone: .secondary) { dismiss() }
                }
            }
            .padding(DesignToken.Spacing.card)
            Divider()

            HSplitView {
                sidebar
                    .frame(minWidth: 220, idealWidth: 240)
                detail
                    .frame(minWidth: 480)
            }
        }
        .frame(width: 860, height: 540)
        .confirmationDialog(
            "Delete this sensor?",
            isPresented: $showingDeleteConfirm,
            titleVisibility: .visible,
            presenting: selected
        ) { sensor in
            Button("Delete", role: .destructive) {
                sensors.removeAll { $0.id == sensor.id }
                store.save(sensors)
                selectedID = sensors.first?.id
                results = []
            }
            Button("Cancel", role: .cancel) {}
        } message: { sensor in
            Text(
                String(
                    format: String(
                        localized:
                            "%@ and its SSH settings will be removed from this Mac. Nothing is changed on the remote Mac."
                    ),
                    sensor.name))
        }
        .task(id: PollKey(id: selectedID, enabled: autoRefresh)) {
            guard autoRefresh, let selected else { return }
            while !Task.isCancelled, autoRefresh {
                try? await Task.sleep(nanoseconds: 60_000_000_000)
                if !Task.isCancelled, autoRefresh, !isScanning {
                    scan(selected, clear: false)
                }
            }
        }
        .sheet(isPresented: $showingRemoteCapture) {
            if let selected {
                RemoteCaptureSheet(sensor: selected)
            }
        }
        .sheet(isPresented: $showingMultiCapture) {
            MultiSensorCaptureSheet(sensors: sensors)
        }
        .sheet(isPresented: $showingDiscovery) {
            SensorDiscoverySheet { found in
                editingSensor = RemoteSensor.new(
                    name: found.name, host: found.host,
                    username: found.suggestedUser ?? "", port: found.port)
                showingEditor = true
            }
        }
        .sheet(isPresented: $showingEditor) {
            RemoteSensorEditor(sensor: editingSensor) { sensor in
                if let index = sensors.firstIndex(where: { $0.id == sensor.id }) {
                    sensors[index] = sensor
                } else {
                    sensors.append(sensor)
                }
                selectedID = sensor.id
                store.save(sensors)
            }
        }
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            if sensors.isEmpty {
                VStack(spacing: DesignToken.Spacing.tight) {
                    Image(systemName: "server.rack")
                        .foregroundColor(DesignToken.Surface.emptyStateGlyph)
                    Text("No sensors")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(selection: $selectedID) {
                    ForEach(sensors) { sensor in
                        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                            Text(sensor.name).font(.caption.bold())
                            Text("ssh \(sensor.username)@\(sensor.host):\(sensor.port)")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                        .tag(sensor.id)
                        .contextMenu {
                            Button("Open in Terminal") { openTerminal(sensor) }
                            Button("Copy SSH command") {
                                TerminalLauncher.copy(SSHLaunchCommand(sensor: sensor).command)
                            }
                        }
                    }
                }
                .listStyle(.sidebar)
            }
            Divider()
            HStack {
                Button {
                    showingDiscovery = true
                } label: {
                    Image(systemName: "antenna.radiowaves.left.and.right")
                }
                .help("Find sensors on the LAN")
                .accessibilityLabel("Find sensors on the LAN")
                Button {
                    editingSensor = nil
                    showingEditor = true
                } label: {
                    Image(systemName: "plus")
                }
                .help("Add sensor")
                .accessibilityLabel("Add sensor")
                Button {
                    if let selected {
                        editingSensor = selected
                        showingEditor = true
                    }
                } label: {
                    Image(systemName: "pencil")
                }
                .disabled(selected == nil)
                .help("Edit sensor")
                .accessibilityLabel("Edit sensor")
                Spacer()
                Button(role: .destructive) {
                    showingDeleteConfirm = true
                } label: {
                    Image(systemName: "trash")
                }
                .disabled(selected == nil)
                .help("Delete sensor")
                .accessibilityLabel("Delete sensor")
            }
            .buttonStyle(.borderless)
            .padding(DesignToken.Spacing.small)
        }
    }

    @ViewBuilder
    private var detail: some View {
        if let selected {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.compact) {
                HStack {
                    VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                        Text(selected.name).font(Theme.Typography.cardTitle)
                        Text("ssh \(selected.username)@\(selected.host):\(selected.port)")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Toggle("Auto 60 s", isOn: $autoRefresh)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                    if isScanning {
                        ProgressView().controlSize(.small)
                    }
                    AppButton(
                        "Scan Remote", tone: .primary, isBusy: isScanning, isEnabled: !isScanning
                    ) { scan(selected) }
                    Button("Capture…") { showingRemoteCapture = true }
                        .disabled(isScanning)
                    if sensors.count > 1 {
                        Button("Capture on all…") { showingMultiCapture = true }
                            .disabled(isScanning)
                            .help(
                                "Capture from every saved sensor and merge the files into one pcapng."
                            )
                    }
                    Button {
                        openTerminal(selected)
                    } label: {
                        Label("Terminal", systemImage: "terminal")
                    }
                    .help("Open an SSH session in Terminal. No password is stored.")
                    .disabled(!SSHLaunchCommand(sensor: selected).isUsable)
                }
                .padding(.horizontal, DesignToken.Spacing.medium)
                .padding(.top, DesignToken.Spacing.medium)

                if let errorMessage {
                    Text(errorMessage)
                        .font(.caption)
                        .foregroundColor(AppPalette.danger)
                        .textSelection(.enabled)
                        .padding(.horizontal, DesignToken.Spacing.medium)
                }

                if results.isEmpty && !isScanning {
                    VStack(spacing: DesignToken.Spacing.small) {
                        Image(systemName: "antenna.radiowaves.left.and.right")
                            .font(Theme.Typography.emptyStateIcon)
                            .foregroundColor(Theme.Surface.emptyStateGlyph)
                        Text("No remote scan yet")
                            .font(Theme.Typography.cardTitle)
                        Text("The sensor must have Remote Login enabled and your SSH key authorized.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    AppTable(
                        columns: [
                            AppTableColumn(
                                id: "ssid", title: "SSID", minWidth: 130,
                                value: { .text($0.ssid) }
                            ) { Text($0.ssid) },
                            AppTableColumn(
                                id: "band", title: "Band", minWidth: 50,
                                value: { .text($0.band) }
                            ) { Text($0.band) },
                            AppTableColumn(
                                id: "channel", title: "Ch", minWidth: 36,
                                value: { .number($0.channel) }
                            ) { Text("\($0.channel)").monospacedDigit() },
                            AppTableColumn(
                                id: "width", title: "Width", minWidth: 60,
                                value: { .number($0.widthMHz) }
                            ) { Text("\($0.widthMHz) MHz") },
                            AppTableColumn(
                                id: "rssi", title: "RSSI", minWidth: 48,
                                value: { .number($0.rssi) }
                            ) { Text("\($0.rssi)").foregroundColor(rssiColor($0.rssi)) },
                            AppTableColumn(
                                id: "snr", title: "SNR", minWidth: 36,
                                value: { .number($0.snr) }
                            ) { Text($0.snr.map(String.init) ?? "—") },
                            AppTableColumn(
                                id: "phy", title: "PHY", minWidth: 80,
                                value: { .text($0.phy) }
                            ) { Text($0.phy) },
                            AppTableColumn(
                                id: "security", title: "Security", minWidth: 90,
                                value: { .text($0.security) }
                            ) { Text($0.security) },
                        ],
                        rows: results, initialKey: "rssi", ascending: false)
                }
            }
        } else {
            VStack(spacing: DesignToken.Spacing.small) {
                Image(systemName: "server.rack")
                    .font(Theme.Typography.emptyStateIcon)
                    .foregroundColor(Theme.Surface.emptyStateGlyph)
                Text("Add a remote sensor")
                    .font(Theme.Typography.cardTitle)
                AppButton("Add Sensor", tone: .primary) {
                    editingSensor = nil
                    showingEditor = true
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// P3.9: hand `ssh` to Terminal. The command is fully quoted and carries
    /// no credentials; key-based login is the user's own setup.
    private func openTerminal(_ sensor: RemoteSensor) {
        let launch = SSHLaunchCommand(sensor: sensor)
        guard launch.isUsable else {
            errorMessage = String(localized: "This sensor has no usable host.")
            return
        }
        Task {
            let result = await TerminalLauncher.open(command: launch.command)
            if !result.succeeded {
                errorMessage = result.message
            }
        }
    }

    private func scan(_ sensor: RemoteSensor, clear: Bool = true) {
        if clear {
            errorMessage = nil
            results = []
        }
        isScanning = true
        Task {
            do {
                let scanned = try await Task.detached(priority: .userInitiated) {
                    try await RemoteSensorService.scan(sensor)
                }.value
                await MainActor.run {
                    isScanning = false
                    results = scanned
                    if scanned.isEmpty { errorMessage = String(localized: "The sensor returned no wireless networks.") }
                }
            } catch {
                await MainActor.run {
                    isScanning = false
                    errorMessage = String(
                        format: String(localized: "Remote scan failed: %@"),
                        error.localizedDescription)
                }
            }
        }
    }

    private func rssiColor(_ rssi: Int) -> Color {
        switch rssi {
        case (-55)...: return AppPalette.ok
        case (-70)...: return AppPalette.warning
        default: return AppPalette.danger
        }
    }
}

private struct RemoteSensorEditor: View {
    @Environment(\.dismiss) private var dismiss
    let sensor: RemoteSensor?
    let onSave: (RemoteSensor) -> Void

    @State private var name: String
    @State private var host: String
    @State private var username: String
    @State private var port: String
    @State private var identityFile: String

    init(sensor: RemoteSensor?, onSave: @escaping (RemoteSensor) -> Void) {
        self.sensor = sensor
        self.onSave = onSave
        _name = State(initialValue: sensor?.name ?? "Remote Mac")
        _host = State(initialValue: sensor?.host ?? "")
        _username = State(initialValue: sensor?.username ?? NSUserName())
        _port = State(initialValue: String(sensor?.port ?? 22))
        _identityFile = State(initialValue: sensor?.identityFile ?? "")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
            AppSheetHeader(
                icon: "antenna.radiowaves.left.and.right",
                title: sensor == nil ? "Add remote sensor" : "Edit remote sensor")
            Grid(
                alignment: .leading, horizontalSpacing: DesignToken.Spacing.compact,
                verticalSpacing: DesignToken.Spacing.small
            ) {
                GridRow {
                    Text("Name")
                    TextField("Office Mac", text: $name)
                        .frame(minWidth: 200, maxWidth: 360)
                }
                GridRow {
                    Text("Host")
                    TextField("192.168.1.20", text: $host)
                        .frame(minWidth: 200, maxWidth: 360)
                }
                GridRow {
                    Text("User")
                    TextField("username", text: $username)
                        .frame(minWidth: 200, maxWidth: 360)
                }
                GridRow {
                    Text("Port"); TextField("22", text: $port).frame(width: 80)
                }
                GridRow {
                    Text("SSH key")
                    TextField("~/.ssh/id_ed25519 (optional)", text: $identityFile)
                        .frame(minWidth: 200, maxWidth: 360)
                }
            }
            HStack {
                Spacer()
                AppButton("Cancel", tone: .secondary) { dismiss() }
                AppButton("Save", tone: .primary, isEnabled: !(host.isEmpty || username.isEmpty)) {
                    let sensor = RemoteSensor(
                        id: sensor?.id ?? UUID(),
                        name: name.trimmingCharacters(in: .whitespaces).isEmpty ? "Remote sensor" : name,
                        host: host.trimmingCharacters(in: .whitespaces),
                        username: username.trimmingCharacters(in: .whitespaces),
                        port: Int(port) ?? 22,
                        identityFile: identityFile.isEmpty ? nil : identityFile
                    )
                    onSave(sensor)
                    dismiss()
                }
            }
        }
        .appSheet(width: DesignToken.Layout.sheetWidthCompact)
    }
}

private struct PollKey: Hashable {
    let id: UUID?
    let enabled: Bool
}
