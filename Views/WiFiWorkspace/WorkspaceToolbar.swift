import LanFiCore
import AppKit
import Combine
import SwiftUI

struct BandFilterChip: View {
    let title: String
    let color: Color
    @Binding var isOn: Bool

    var body: some View {
        AppChip(title: title, tint: color, isOn: isOn) {
            isOn.toggle()
        }
        .accessibilityLabel(Text(title))
    }
}

/// One chip of the scan-mode row. It borrows the table's band-filter look —
/// the app's established style for a set of exclusive toggles — instead of a
/// native popup button.
struct ScanModeChip: View {
    let mode: ScanMode
    let isOn: Bool
    let action: () -> Void

    var body: some View {
        AppChip(title: mode.title, isOn: isOn, action: action)
            .fixedSize()
            .help(mode.title)
            .accessibilityLabel(Text(mode.title))
            .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// Тулбар с унифицированными кнопками настроек
struct ToolbarView: View {
    @ObservedObject var viewModel: AnalyzerViewModel
    @ObservedObject var passiveScan: PassiveScanViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Binding var showInspector: Bool
    @EnvironmentObject private var uiState: AppUIState
    @Binding var showingScanModes: Bool
    @FocusState private var isSearchFocused: Bool
    @AppStorage(AppSettingsKey.toolbarSearch.rawValue) private var showSearch = true
    @AppStorage(AppSettingsKey.toolbarExport.rawValue) private var showExport = true
    /// Freeze the countdown while the interval popover is open.
    @State private var isRefreshMenuOpen = false
    @State private var menuOpenedAt = Date()
    @State private var isRefreshHovering = false
    /// The countdown is driven by a value, not by a `TimelineView` inside the
    /// button's label: a label that rebuilt itself twice a second gave the
    /// popover a new anchor, so a click could open and immediately dismiss it.
    @State private var countdownTick = Date()
    private let countdown = Timer.publish(every: 0.5, on: .main, in: .common)
        .autoconnect()

    private func focusSearchIfRequested() {
        guard uiState.focusNetworkSearch else { return }
        isSearchFocused = true
        uiState.focusNetworkSearch = false
    }

    private var diagnosticsButton: some View {
        ToolbarIconButton(
            systemImage: "stethoscope",
            label: "Open diagnostics",
            help: "Diagnostics"
        ) {
            NotificationCenter.default.post(
                name: .lanfiShowToolkit, object: nil,
                userInfo: ["tool": ToolboxTool.internetCheck.rawValue])
        }
    }

    /// Scan interface picker: any CoreWLAN radio macOS exposes can be used, so
    /// the label is a menu instead of a static caption. The choice is persisted
    /// where `WiFiScanner` and `PassiveScanEngine` read it, and selecting an
    /// adapter restarts the loop so the next scan uses the new radio.
    private var scanInterfaceMenu: some View {
        Menu {
            Picker("Scan interface", selection: scanInterfaceBinding) {
                Text("System default").tag("")
                ForEach(WiFiInterfaceCatalog.names(), id: \.self) { name in
                    Text(name).tag(name)
                }
            }
        } label: {
            AppIconMenuLabel(systemImage: "antenna.radiowaves.left.and.right", isActive: preferredInterface != nil)
        }
        .appMenuStyle()
        .appToolbarChrome(isActive: preferredInterface != nil)
        .help(
            preferredInterface.map { String(localized: "Scanning with \($0)") }
                ?? String(localized: "System default interface")
        )
        .accessibilityLabel("Scan interface")
        .accessibilityValue(preferredInterface ?? String(localized: "System default"))
    }

    private var preferredInterface: String? {
        let value = UserDefaults.standard.string(forKey: AppSettingsKey.wifiInterface.rawValue)
        return (value?.isEmpty ?? true) ? nil : value
    }

    private var scanInterfaceBinding: Binding<String> {
        Binding(
            get: { preferredInterface ?? "" },
            set: { viewModel.selectScanInterface($0.isEmpty ? nil : $0) })
    }

    private var intervals: [Double] { ScanCadence.choices(including: viewModel.refreshInterval) }

    /// The countdown pill is the interval menu: clicking it sets the scan
    /// cadence, opens the custom-interval sheet, or pauses auto-scan.
    private var refreshMenu: some View {
        // A popover instead of a native `Menu`: a menu tracks the mouse on its
        // own run loop, so an animated label inside it makes the list jump and
        // can dismiss it. The popover also gives us an explicit `isPresented`,
        // which is what stops the timer while the list is open.
        Button {
            menuOpenedAt = Date()
            isRefreshMenuOpen.toggle()
        } label: {
            refreshCountdown
        }
        .buttonStyle(.plain)
        .popover(isPresented: $isRefreshMenuOpen, arrowEdge: .bottom) {
            refreshMenuContent
        }
        .help(
            viewModel.isAutoScanPaused
                ? "Auto-scan is paused. Click to choose the refresh interval."
                : "Refresh interval"
        )
        .accessibilityLabel("Refresh interval")
        .accessibilityValue(
            viewModel.isAutoScanPaused
                ? String(localized: "Paused") : AppUIState.intervalLabel(viewModel.refreshInterval))
    }

    /// Contents of the interval popover. Every row closes the popover, so a
    /// choice applies once and the frozen countdown resumes on dismissal.
    private var refreshMenuContent: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
            Text("Refresh interval")
                .appSectionLabel()
                .padding(.horizontal, DesignToken.Spacing.compact)
                .padding(.bottom, DesignToken.Spacing.hairline)
            ForEach(intervals, id: \.self) { value in
                AppListRow(
                    title: AppUIState.intervalLabel(value),
                    isSelected: viewModel.refreshInterval == value
                ) {
                    viewModel.updateRefreshInterval(to: value)
                    isRefreshMenuOpen = false
                }
            }
            Divider().padding(.vertical, DesignToken.Spacing.tight)
            AppListRow(icon: "slider.horizontal.3", title: String(localized: "Custom Interval...")) {
                isRefreshMenuOpen = false
                uiState.editInterval(viewModel.refreshInterval)
            }
            AppListRow(
                icon: viewModel.isAutoScanPaused ? "play.fill" : "pause.fill",
                title: viewModel.isAutoScanPaused
                    ? String(localized: "Resume auto-scan") : String(localized: "Pause auto-scan")
            ) {
                viewModel.isAutoScanPaused.toggle()
                isRefreshMenuOpen = false
            }
        }
        .padding(DesignToken.Spacing.small)
        .frame(width: 220)
    }

    private var refreshCountdown: some View {
        countdownLabel(at: isRefreshMenuOpen ? menuOpenedAt : countdownTick)
    }

    private func countdownLabel(at date: Date) -> some View {
        let remaining = remainingUntilRefresh(at: date)
        let paused = viewModel.isAutoScanPaused
        return HStack(spacing: DesignToken.Spacing.tight) {
            Image(systemName: paused ? "pause.fill" : "clock")
                .font(DesignToken.Typography.sectionLabel)
            Text(paused ? String(localized: "Paused") : AppUIState.intervalLabel(remaining.rounded(.up)))
                .font(.caption2.monospacedDigit())
                .lineLimit(1)
                .fixedSize()
            Image(systemName: "chevron.down")
                .font(DesignToken.Typography.badge)
                .foregroundColor(.secondary)
        }
        .foregroundColor(
            paused ? .secondary : (remaining <= 1 ? .accentColor : .secondary)
        )
        .padding(.horizontal, DesignToken.Spacing.small)
        .frame(height: DesignToken.Toolbar.height)
        .background(
            isRefreshHovering
                ? DesignToken.Surface.accentFill : Theme.Surface.panel
        )
        .cornerRadius(DesignToken.Radius.control)
        .overlay(
            RoundedRectangle(cornerRadius: DesignToken.Radius.control)
                .stroke(
                    isRefreshHovering
                        ? DesignToken.Surface.tintStroke(AppPalette.info)
                        : Color.secondary.opacity(DesignToken.Toolbar.strokeOpacity),
                    lineWidth: DesignToken.Stroke.hairline)
        )
        .contentShape(Rectangle())
        .onHover { isRefreshHovering = $0 }
        .accessibilityHidden(true)
    }

    private func chooseMode(_ mode: ScanMode) {
        viewModel.selectScanMode(mode)
        if mode != .active { showingScanModes = true }
    }

    private var scanModePicker: some View {
        HStack(spacing: DesignToken.Spacing.tight) {
            ForEach(ScanMode.allCases) { mode in
                ScanModeChip(mode: mode, isOn: passiveScan.mode == mode) {
                    chooseMode(mode)
                }
            }
        }
        .help("Scan mode: active, passive or directed")
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Scan mode")
    }

    private func remainingUntilRefresh(at date: Date) -> Double {
        guard let timer = viewModel.timer, timer.isValid else { return viewModel.currentScanInterval }
        return max(0, timer.fireDate.timeIntervalSince(date))
    }

    /// Hardware-only screens that need analyzer context or a full-size window:
    /// they open as sheets from the analyzer rather than as toolkit sections.
    private var wifiToolsMenu: some View {
        Menu {
            Button("Scan Mode & Channel Plan…") { postWiFiTool("scanModes") }
            Divider()
            Button("Hardware Spectrum…") { postWiFiTool("spectrum") }
            Button("Analyze Capture…") { postWiFiTool("analyze") }
            Button("Remote Sensors…") { postWiFiTool("sensors") }
        } label: {
            AppIconMenuLabel(systemImage: "wrench.and.screwdriver")
        }
        .appMenuStyle()
        .appToolbarChrome()
        .accessibilityLabel("Wi-Fi Tools")
        .help("Spectrum, capture analysis and remote sensors")
    }

    private func postWiFiTool(_ tool: String) {
        NotificationCenter.default.post(
            name: .lanfiShowWiFiTool, object: nil, userInfo: ["tool": tool])
    }

    var body: some View {
        HStack(spacing: DesignToken.Spacing.small) {

            // 1. LEFT CONTROLS (Refresh & Settings)
            HStack(spacing: DesignToken.Toolbar.spacing) {
                ToolbarIconButton(
                    systemImage: "arrow.clockwise",
                    label: "Refresh scan",
                    help: "Refresh now"
                ) {
                    viewModel.refresh()
                }
                .disabled(viewModel.loadedSession != nil || viewModel.isScanning)

                ToolbarIconButton(
                    systemImage: viewModel.isAutoScanPaused ? "play.fill" : "pause.fill",
                    label: viewModel.isAutoScanPaused ? "Resume auto-scan" : "Pause auto-scan",
                    help: viewModel.isAutoScanPaused ? "Resume auto-scan" : "Pause auto-scan",
                    isActive: viewModel.isAutoScanPaused
                ) {
                    viewModel.isAutoScanPaused.toggle()
                }
                .disabled(viewModel.loadedSession != nil || passiveScan.mode != .active)

                refreshMenu
                    .disabled(viewModel.loadedSession != nil || passiveScan.mode != .active)

                scanInterfaceMenu

                ViewThatFits(in: .horizontal) {
                    scanModePicker.fixedSize()
                    Menu {
                        ForEach(ScanMode.allCases) { mode in
                            Button {
                                chooseMode(mode)
                            } label: {
                                Label(mode.title, systemImage: mode.systemImage)
                            }
                        }
                    } label: {
                        AppMenuLabel(title: passiveScan.mode.title, systemImage: passiveScan.mode.systemImage)
                    }
                    .appMenuStyle()
                    .accessibilityLabel("Scan mode")
                }
                .disabled(viewModel.loadedSession != nil)

                // B. Меню Настроек (Шестеренка) - унифицированный стиль
                Menu {
                    // Секция 1: Мониторинг
                    Section {
                        Picker(
                            "Scan Interval:",
                            selection: Binding(
                                get: { viewModel.refreshInterval },
                                set: { viewModel.updateRefreshInterval(to: $0) }
                            )
                        ) {
                            ForEach(intervals, id: \.self) { interval in
                                Text(AppUIState.intervalLabel(interval)).tag(interval)
                            }
                        }
                        Button("Custom Interval...") {
                            uiState.editInterval(viewModel.refreshInterval)
                        }
                    } header: {
                        Text("Monitoring")
                    }

                    Divider()

                    // Секция 2: Фильтры (слайдер сигнала)
                    Section {
                        Text("Min Signal: \(Int(viewModel.minSignalThreshold)) dBm")
                        Slider(value: $viewModel.minSignalThreshold, in: -100...(-30)) {
                            Text("Threshold")
                        }
                    } header: {
                        Text("Filters")
                    }

                    Divider()

                    // Секция 3: Отображение
                    Section {
                        Picker("Remove inactive after:", selection: $viewModel.removeAfterInterval) {
                            ForEach(NetworkRemovalInterval.allCases) { Text($0.title).tag($0) }
                        }

                        Picker("Signal Unit:", selection: $viewModel.signalDisplayMode) {
                            ForEach(SignalDisplayMode.allCases) { Text($0.rawValue).tag($0) }
                        }
                    } header: {
                        Text("Display")
                    }

                } label: {
                    AppIconMenuLabel(systemImage: "gearshape")
                }
                .appMenuStyle()
                .appToolbarChrome()
                .help("Settings & Monitoring Control")
                .accessibilityLabel("Scan settings")
            }

            // 3. Search
            if showSearch || uiState.focusNetworkSearch || isSearchFocused || !viewModel.searchText.isEmpty {
                AppSearchField(
                    placeholder: "Search...",
                    text: $viewModel.searchText,
                    focus: $isSearchFocused,
                    isCompact: true
                )
                .onAppear { focusSearchIfRequested() }
                .onChange(of: uiState.focusNetworkSearch) { _ in focusSearchIfRequested() }
                .frame(minWidth: 80, maxWidth: Theme.Layout.controlWidthWide)
                .overlay(
                    RoundedRectangle(cornerRadius: DesignToken.Radius.control).stroke(
                        Color.secondary.opacity(DesignToken.Toolbar.strokeOpacity),
                        lineWidth: DesignToken.Stroke.hairline))
            }

            Spacer(minLength: 0)
            if let connected = viewModel.connectedNetwork {
                ViewThatFits(in: .horizontal) {
                    Label("\(connected.displayName) · \(connected.signal) dBm", systemImage: "wifi")
                        .fixedSize()
                    Label("\(connected.signal) dBm", systemImage: "wifi").fixedSize()
                    Image(systemName: "wifi")
                }
                .font(.caption.monospacedDigit())
                .foregroundColor(AppPalette.ok)
                .lineLimit(1)
                .padding(.horizontal, Theme.Spacing.small)
                .frame(height: Theme.Toolbar.height)
                .background(Theme.Surface.tintFill(AppPalette.ok), in: Capsule())
                .help("\(connected.displayName) · \(connected.signal) dBm")
            }

            // 4. Right Controls
            HStack(spacing: DesignToken.Spacing.small) {

                // Notifications live in Settings → Alerts; the bell is only a
                // shortcut there, so the switches are never duplicated on the
                // analyzer.
                ToolbarIconButton(
                    systemImage: "bell",
                    label: "Notification settings",
                    help: "Notification settings"
                ) {
                    SettingsRouter.shared.open(.alerts)
                }

                wifiToolsMenu

                diagnosticsButton

                // Export
                if showExport {
                    Menu {
                        Button("Export CSV…") { viewModel.exportCSV() }
                        Button("Export JSON…") { viewModel.exportJSON() }
                    } label: {
                        AppIconMenuLabel(systemImage: "square.and.arrow.up")
                    }
                    .appMenuStyle()
                    .appToolbarChrome()
                    .help("Export scan results")
                    .accessibilityLabel("Export scan results")
                }
                // Inspector Toggle
                ToolbarIconButton(
                    systemImage: "sidebar.right",
                    label: "Toggle inspector",
                    help: "Toggle Inspector",
                    isActive: showInspector
                ) {
                    if reduceMotion {
                        showInspector.toggle()
                    } else {
                        withAnimation(.spring(response: 0.3)) { showInspector.toggle() }
                    }
                }

                // Location Alert
                if !viewModel.isLocationAuthorized {
                    ToolbarIconButton(
                        systemImage: "location.slash.fill",
                        label: "Open location settings",
                        help: "Location access required",
                        tint: AppPalette.warning
                    ) {
                        viewModel.openSystemLocationSettings()
                    }
                }
            }
        }
        .padding(DesignToken.Spacing.compact)
        .background(Material.bar)
        .overlay(
            Rectangle().frame(height: Theme.Stroke.hairline).foregroundColor(Color(nsColor: .separatorColor)),
            alignment: .bottom
        )
        .onReceive(countdown) { date in
            if !isRefreshMenuOpen { countdownTick = date }
        }
    }
}
