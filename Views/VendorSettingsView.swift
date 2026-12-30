import AppKit
import LanFiCore
import SwiftUI
import UniformTypeIdentifiers

/// Sidebar settings (D6). The screens themselves are unchanged; only the
/// navigation moved from a eleven-tab TabView to a grouped sidebar, and the
/// last section is remembered across launches.
struct SettingsView: View {
    @EnvironmentObject private var diagnostics: DiagnosticsViewModel
    @EnvironmentObject private var analyzer: AnalyzerViewModel

    @AppStorage(AppSettingsKey.settingsSection.rawValue) private var storedSection = SettingsSection.general.rawValue
    @ObservedObject private var router = SettingsRouter.shared

    private var selection: Binding<String> {
        Binding(
            get: { section == .colors ? SettingsSection.columns.rawValue : section.rawValue },
            set: { if $0 != selection.wrappedValue { storedSection = $0 } })
    }

    private var section: SettingsSection {
        SettingsContract.section(rawValue: storedSection)
    }

    private let fixtureSection: SettingsSection?

    init(fixtureSection: SettingsSection? = nil) {
        self.fixtureSection = fixtureSection
    }

    var body: some View {
        if let fixtureSection {
            page(fixtureSection)
                .frame(
                    minWidth: DesignToken.Layout.settingsDetailMinWidth, minHeight: DesignToken.Layout.settingsHeight
                )
                .appTableDensity()
                .background(Theme.Surface.window)
        } else {
            settings
        }
    }

    private var settings: some View {
        NavigationSplitView {
            List(selection: selection) {
                Section("Application") {
                    rows([.general, .alerts, .wifi, .privacy, .openSource])
                }
                Section("Analysis") {
                    rows([.vendors, .columns, .diagnostics, .hardware, .toolkit])
                }
                Section("Integrations") {
                    rows([.automation, .controllers, .mcp])
                }
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(
                min: DesignToken.Layout.settingsSidebarMin,
                ideal: DesignToken.Layout.settingsSidebarIdeal,
                max: DesignToken.Layout.settingsSidebarMax)
        } detail: {
            detail
                .frame(minWidth: DesignToken.Layout.settingsDetailMinWidth, maxWidth: .infinity, maxHeight: .infinity)
        }
        .frame(
            minWidth: DesignToken.Layout.settingsWidth,
            minHeight: DesignToken.Layout.settingsHeight
        )
        .appTableDensity()
        .onAppear { applyPendingSection() }
        .onChange(of: router.pending) { _ in applyPendingSection() }
    }

    /// Opens the page a palette entry asked for. The request is consumed once,
    /// so reopening Settings later does not jump back to an old page.
    private func applyPendingSection() {
        guard let section = router.takePending() else { return }
        storedSection = section.rawValue
    }

    private func rows(_ sections: [SettingsSection]) -> some View {
        ForEach(sections) { item in
            Label(item == .columns ? String(localized: "Table") : item.title, systemImage: item.icon)
                .tag(item.rawValue)
        }
    }

    @ViewBuilder
    private var detail: some View {
        page(section)
    }

    @ViewBuilder
    private func page(_ section: SettingsSection) -> some View {
        switch section {
        case .general: GeneralSettingsPage()
        case .alerts: AlertSettingsView()
        case .wifi: WiFiSettingsView()
        case .vendors: VendorSettingsView()
        case .colors, .columns:
            VStack(spacing: 0) {
                ToolkitHeaderBar {
                    AppTabBar(
                        items: [
                            .init(id: SettingsSection.columns.rawValue, title: "Columns", icon: "tablecells"),
                            .init(id: SettingsSection.colors.rawValue, title: "Colors", icon: "paintpalette"),
                        ],
                        selection: Binding(get: { section.rawValue }, set: { storedSection = $0 }))
                }
                if section == .colors {
                    ColorRulesSettingsView(viewModel: analyzer)
                } else {
                    ExpressionColumnsSettingsView(viewModel: analyzer)
                }
            }
        case .diagnostics: DiagnosticsSettingsView()
        case .hardware: HardwareSettingsView()
        case .automation: AutomationSettingsView(viewModel: analyzer)
        case .controllers: ControllersSettingsView()
        case .mcp: MCPSettingsView()
        case .privacy: PrivacySettingsPage()
        case .toolkit: ToolkitSettingsPage()
        case .openSource: OpenSourceLicensesView()
        }
    }
}

private struct WiFiSettingsView: View {
    @EnvironmentObject private var analyzer: AnalyzerViewModel
    @ObservedObject private var access = LocationAccessCenter.shared
    @State private var settings = AppSettingsStore.shared.settings
    @State private var interfaces: [String] = []
    @AppStorage(AppSettingsKey.signalSmoothing.rawValue)
    private var smoothingRaw = SignalSmoothingMode.exponential.rawValue

    private var selection: ScanInterfaceSelection {
        SettingsContract.scanInterfaceSelection(
            saved: analyzer.preferredScanInterfaceName, available: interfaces)
    }

    var body: some View {
        Form {
            Section("Wi-Fi adapter") {
                Picker(
                    "Scan interface",
                    selection: Binding(
                        get: { selection.selected },
                        set: { analyzer.selectScanInterface($0.isEmpty ? nil : $0) }
                    )
                ) {
                    Text("System default").tag("")
                    ForEach(selection.options, id: \.self) { name in
                        Text(name).tag(name)
                    }
                }
                if let unavailable = selection.savedUnavailable {
                    AppBanner(
                        Text(
                            String(
                                format: String(
                                    localized:
                                        "Saved adapter %@ is not available. The system default is used instead."
                                ), unavailable)),
                        tone: .warning,
                        style: .strip
                    ) {
                        Button("Use system default") {
                            analyzer.selectScanInterface(nil)
                        }
                        .controlSize(.small)
                    }
                }
                if selection.options.isEmpty {
                    Text("No Wi-Fi adapters available.")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                Text("External USB Wi-Fi adapters appear here when macOS exposes them through CoreWLAN.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            Section("Scanning") {
                Toggle("Scan automatically on launch", isOn: binding(\.scanOnLaunch))
                Toggle("Slow scans in background and Low Power Mode", isOn: binding(\.scan.reduceInBackground))
                    .onChange(of: settings.scan.reduceInBackground) { _ in
                        analyzer.refreshScanCadence()
                    }
                LabeledContent("Location access") {
                    StatusPill(
                        text: locationTitle,
                        tone: access.state == .granted ? .good : .warning)
                }
                if access.state != .granted {
                    HStack(spacing: DesignToken.Spacing.small) {
                        Button(access.state == .undecided ? "Allow Location Access" : "Open Location Services") {
                            if access.state == .undecided {
                                access.request()
                            } else {
                                access.openSystemSettings()
                            }
                        }
                        Text("Required for SSID/BSSID")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
            }
            Section("Signal smoothing") {
                Picker("Method", selection: $smoothingRaw) {
                    Text("Exponential average").tag(SignalSmoothingMode.exponential.rawValue)
                    Text("Hysteresis EMA").tag(SignalSmoothingMode.hysteresis.rawValue)
                    Text("Kalman filter").tag(SignalSmoothingMode.kalman.rawValue)
                }
                Text(
                    "Smooths the RSSI readout in the AP radar and the client locator. The exponential average reacts fastest; hysteresis ignores small wobble but follows a real move; the Kalman filter is the steadiest and lags a step change."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding(DesignToken.Spacing.large)
        .onAppear {
            interfaces = WiFiInterfaceCatalog.names()
            settings = AppSettingsStore.shared.settings
            access.refresh()
        }
        .onReceive(NotificationCenter.default.publisher(for: .lanFiSettingsDidChange)) { _ in
            settings = AppSettingsStore.shared.settings
        }
    }

    private var locationTitle: String {
        switch access.state {
        case .granted: return String(localized: "Allowed")
        case .denied: return String(localized: "Denied")
        case .undecided: return String(localized: "Not requested")
        }
    }

    private func binding<T>(_ keyPath: WritableKeyPath<AppSettings, T>) -> Binding<T> {
        Binding(
            get: { settings[keyPath: keyPath] },
            set: { newValue in
                AppSettingsStore.shared.set(keyPath, to: newValue)
                settings = AppSettingsStore.shared.settings
            }
        )
    }
}

private struct VendorSettingsView: View {
    @State private var prefix = ""
    @State private var vendor = ""
    @State private var overrides = OUIParser.customOverrides()
    @State private var isUpdating = false
    @State private var status: String?
    @State private var errorMessage: String?
    @State private var overrideStatus: String?
    @State private var lastUpdated = OUIUpdater.lastUpdated
    @State private var autoUpdate = OUIUpdater.isAutoUpdateEnabled

    var body: some View {
        Form {
            Section("Vendor database") {
                LabeledContent("Bundled + downloaded") {
                    Text(lastUpdated.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "Bundled only")
                        .foregroundColor(.secondary)
                }
                Toggle("Update automatically (weekly)", isOn: $autoUpdate)
                    .onChange(of: autoUpdate) { newValue in
                        OUIUpdater.isAutoUpdateEnabled = newValue
                    }
                HStack {
                    Button {
                        updateDatabase()
                    } label: {
                        if isUpdating {
                            ProgressView().controlSize(.small)
                        } else {
                            Label("Update from Wireshark", systemImage: "arrow.down.circle")
                        }
                    }
                    .disabled(isUpdating)
                    if let status {
                        Text(status).font(.caption).foregroundColor(.secondary)
                    }
                }
                if let errorMessage {
                    Text(errorMessage).font(.caption).foregroundColor(AppPalette.danger)
                }
            }

            Section("Custom OUI overrides") {
                HStack {
                    VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                        Text("Prefix").font(.caption2).foregroundColor(.secondary)
                        TextField("", text: $prefix, prompt: Text("AA:BB:CC"))
                            .textFieldStyle(.roundedBorder)
                            .frame(width: DesignToken.Layout.controlWidthComfortable)
                    }
                    VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                        Text("Vendor").font(.caption2).foregroundColor(.secondary)
                        TextField("", text: $vendor, prompt: Text("Acme Corp."))
                            .textFieldStyle(.roundedBorder)
                    }
                    Button("Add") {
                        guard OUIParser.setOverride(prefix: prefix, vendor: vendor) else {
                            errorMessage = String(
                                localized: "Prefix must be 6–9 hex characters and vendor must not be empty.")
                            return
                        }
                        overrides = OUIParser.customOverrides()
                        prefix = ""
                        vendor = ""
                        errorMessage = nil
                        overrideStatus = String(localized: "Override added.")
                    }
                }
                Text("6–9 hex digits, e.g. 001122 or 00:11:22. Overrides apply after the next scan.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                if let overrideStatus {
                    Text(overrideStatus)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                ForEach(overrides.sorted(by: { $0.key < $1.key }), id: \.key) { key, value in
                    HStack {
                        Text(key).font(Theme.Typography.codeCaption)
                        Text(value).font(.caption)
                        Spacer()
                        Button(role: .destructive) {
                            OUIParser.removeOverride(key)
                            overrides = OUIParser.customOverrides()
                            overrideStatus = String(localized: "Override removed.")
                        } label: {
                            Image(systemName: "trash")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Remove OUI override")
                    }
                }
            }

            Section {
                Text("Overrides are stored locally and win over the downloaded database.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding(DesignToken.Spacing.large)
        .onAppear { overrides = OUIParser.customOverrides() }
    }

    private func updateDatabase() {
        isUpdating = true
        errorMessage = nil
        status = nil
        Task {
            do {
                let date = try await OUIUpdater.update()
                await MainActor.run {
                    isUpdating = false
                    lastUpdated = date
                    status = String(localized: "Updated")
                }
            } catch {
                await MainActor.run {
                    isUpdating = false
                    errorMessage = String(format: String(localized: "Lookup failed: %@"), error.localizedDescription)
                }
            }
        }
    }
}

private struct DiagnosticsSettingsView: View {
    @EnvironmentObject private var diagnostics: DiagnosticsViewModel

    var body: some View {
        Form {
            Section("Diagnostics") {
                Text("Source: the last local diagnostics run")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                if let report = diagnostics.report {
                    LabeledContent("Last run") {
                        Text(report.startedAt.formatted(date: .abbreviated, time: .shortened))
                    }
                    LabeledContent("Health") { Text("\(report.healthScore)/100") }
                } else {
                    Text("No diagnostics report yet.").foregroundColor(.secondary)
                }
                Button("Export Diagnostics Bundle…") {
                    DiagnosticsBundleExporter.exportWithPanel(
                        report: diagnostics.report,
                        history: diagnostics.history,
                        interfaces: nil
                    )
                }
                Button("Clear Diagnostics History") {
                    diagnostics.clearHistory()
                }
                .disabled(diagnostics.history.isEmpty && diagnostics.historyMessage == nil)
                if !diagnostics.history.isEmpty {
                    Text(
                        String(
                            format: String(localized: "Saved runs: %d"),
                            diagnostics.history.count)
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                }
                if let historyMessage = diagnostics.historyMessage {
                    Text(historyMessage)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }

            Section("Crash logs") {
                Button("Open Crash Logs Folder") {
                    NSWorkspace.shared.open(CrashLogger.logDirectoryURL())
                }
                Text("Crash logs are local-only and included in the diagnostics bundle. LanFi has no telemetry.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .formStyle(.grouped)
        .padding(DesignToken.Spacing.large)
    }
}
