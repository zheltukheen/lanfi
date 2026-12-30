import LanFiCore
import SwiftUI

struct NetworkToolkitView: View {
    @ObservedObject var toolkit: ToolkitViewModel
    /// Passed explicitly instead of read from the environment: previews, the
    /// snapshot harness and the smoke test build this view without the app's
    /// environment, and the dashboard must still have a meter to read.
    @ObservedObject var meter: MenuBarMeterModel = .shared
    @EnvironmentObject private var diagnostics: DiagnosticsViewModel
    @EnvironmentObject private var interfaces: InterfacesViewModel
    @EnvironmentObject private var uptime: UptimeMonitor
    @EnvironmentObject private var analyzer: AnalyzerViewModel
    @EnvironmentObject private var uiState: AppUIState
    @EnvironmentObject private var survey: SurveyViewModel
    @Environment(\.openWindow) private var openWindow
    @ObservedObject private var access = LocationAccessCenter.shared
    @ObservedObject private var router = AppRouter.shared

    static let locationDependentTools: Set<ToolboxTool> = [
        .wifiAnalyzer, .roamingTest, .siteSurvey, .knownNetworks,
        .securityWatch, .clientAnalytics, .gpsMap, .networkMonitor,
        .lanScanner, .openConnections,
    ]
    @State private var overviewBand: WiFiBand?
    @State private var overviewChannel: SupportedChannel?
    @State private var searchText = ""
    @State private var showingPalette = false
    @State private var showingSupport = false
    @AppStorage(AppSettingsKey.toolkitSidebarWidth.rawValue) private var storedSidebarWidth: Double = 228
    @State private var sidebarDragOffset: CGFloat = 0

    private var currentSidebarWidth: CGFloat {
        max(180, min(360, CGFloat(storedSidebarWidth) + sidebarDragOffset))
    }

    private var searchResults: [ToolboxTool] {
        CommandIndex.tools(for: searchText)
    }

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            sidebarResizer
            VStack(spacing: 0) {
                // The overview already includes the permission in its list of issues.
                // Show the banner only for tools that depend on Wi-Fi identifiers.
                if !access.isAuthorized && Self.locationDependentTools.contains(toolkit.selection) && !isDemo {
                    LocationAccessBanner(access: access)
                }
                if !isWorkspaceTool {
                    detailHeader
                }
                detail
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.Surface.window)
            }
        }
        .frame(
            minWidth: DesignToken.Layout.windowMinWidth,
            minHeight: DesignToken.Layout.windowMinHeight
        )
        .background(Theme.Surface.window)
        .appTableDensity()
        .background {
            if #available(macOS 14.0, *) {
                SettingsOpenerRegistration()
            }
            AppRouterRegistration()
        }
        .alert("Custom Interval", isPresented: $uiState.showingCustomIntervalAlert) {
            TextField("Seconds", text: $uiState.customIntervalText)
            Button("OK") {
                if let value = ScanCadence.parse(uiState.customIntervalText) {
                    analyzer.updateRefreshInterval(to: value)
                }
            }
            .disabled(ScanCadence.parse(uiState.customIntervalText) == nil)
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Enter refresh interval in seconds:") + Text(verbatim: " 0.5–60")
        }
        .sheet(isPresented: $showingPalette) {
            CommandPaletteView { item in
                perform(item)
            }
        }
        .sheet(isPresented: $showingSupport) {
            SupportLanFiView()
        }
        .onChange(of: router.pending) { _ in
            applyPendingRoute()
        }
        .onAppear {
            applyPendingRoute()
            #if DEBUG
                ToolkitSnapshot.captureIfRequested(
                    toolkit: toolkit, analyzer: analyzer, survey: survey, uptime: uptime)
            #endif
        }
    }

    /// The Wi-Fi workspace brings its own toolbar, so it does not need the
    /// generic tool header above it.
    private var isDemo: Bool {
        #if DEBUG
            return DemoData.isEnabled
        #else
            return false
        #endif
    }

    private var isWorkspaceTool: Bool {
        toolkit.selection.screen == .wifiAnalyzer
    }

    /// Runs the destination of a palette entry through the app-level router,
    /// so a palette pick and a menu-bar pick share one owner.
    private func perform(_ item: CommandItem) {
        searchText = ""
        switch item.destination {
        case .tool(let tool):
            AppRouter.shared.request(.tool(tool))
        case .wifiTab(let tab):
            AppRouter.shared.request(.wifiPanel(tab))
        case .settings(let section):
            AppRouter.shared.open(.settings(section))
        }
        applyPendingRoute()
    }

    /// Applies one pending destination from the app-level router. The view may
    /// be mounted after the request (window was closed), so it also runs from
    /// `onAppear`.
    private func applyPendingRoute() {
        guard let destination = router.takePending()?.resolved() else { return }
        switch destination {
        case .tool(let tool, let subroute):
            searchText = ""
            toolkit.select(tool, subroute: subroute)
        case .wifiPanel(let tab):
            uiState.selectedBottomTab = tab
            toolkit.select(.wifiAnalyzer)
        case .search(let query):
            toolkit.select(.wifiAnalyzer)
            analyzer.searchText = query
        case .runDiagnostics:
            toolkit.select(.internetCheck)
            Task { await diagnostics.run() }
        case .settings(let section):
            SettingsRouter.shared.open(section)
        case .device(let tag):
            toolkit.select(.lanScanner)
            DeviceShelfLink.pendingTag = tag
            NotificationCenter.default.post(
                name: .lanfiSelectShelfDevice, object: nil)
        case .commandPalette:
            showingPalette = true
        }
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            searchField
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                        if searchText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                            ForEach(ToolboxSection.allCases) { section in
                                if section != .overview { sectionHeader(section.title) }
                                ForEach(
                                    ToolboxTool.allCases.filter {
                                        $0.section == section && $0.showsInSidebar
                                    }
                                ) { tool in
                                    toolRow(tool)
                                }
                            }
                        } else {
                            sectionHeader(String(localized: "Results"))
                            let matches = searchResults
                            if matches.isEmpty {
                                Text("No tools found")
                                    .font(.caption)
                                    .foregroundColor(.secondary)
                                    .padding(.horizontal, DesignToken.Spacing.compact)
                                    .padding(.vertical, DesignToken.Spacing.small)
                            } else {
                                ForEach(matches) { tool in
                                    toolRow(tool)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, Theme.Spacing.small)
                    .padding(.bottom, Theme.Spacing.small)
                }
                .onAppear { proxy.scrollTo(toolkit.selection.sidebarHost) }
                .onChange(of: toolkit.selection.sidebarHost) { tool in
                    proxy.scrollTo(tool)
                }
                .onChange(of: searchText) { text in
                    if text.isEmpty { proxy.scrollTo(toolkit.selection.sidebarHost) }
                }
            }
            sidebarFooter
        }
        .frame(width: currentSidebarWidth)
        .background(Theme.Surface.subtleFill)
    }

    private static let feedbackURL = URL(string: "https://discord.gg/CR2VZvV834")!

    private var sidebarFooter: some View {
        VStack(spacing: DesignToken.Spacing.small) {
            Divider()
            HStack(spacing: 0) {
                AppIconButton(systemImage: "chevron.left", label: "Back") {
                    searchText = ""
                    toolkit.goBack()
                }
                .keyboardShortcut("[")
                .disabled(toolkit.history.back.isEmpty)
                AppIconButton(systemImage: "chevron.right", label: "Forward") {
                    searchText = ""
                    toolkit.goForward()
                }
                .keyboardShortcut("]")
                .disabled(toolkit.history.forward.isEmpty)
                AppIconButton(systemImage: "command", label: "Quick actions") { showingPalette = true }
                Spacer(minLength: 0)
                Link(destination: Self.feedbackURL) {
                    Image(systemName: "bubble.left.and.bubble.right")
                        .frame(width: DesignToken.Toolbar.iconWidth, height: DesignToken.Toolbar.height)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("Open the LanFi Discord server")
                .accessibilityLabel("Feedback")
                AppIconButton(systemImage: "heart", label: "Support LanFi") { showingSupport = true }
            }
        }
        .padding(.horizontal, DesignToken.Spacing.small)
        .padding(.bottom, DesignToken.Spacing.small)
    }

    private var sidebarResizer: some View {
        PanelResizer(
            onChanged: { sidebarDragOffset = $0 },
            onEnded: {
                storedSidebarWidth = Double(currentSidebarWidth)
                sidebarDragOffset = 0
            }
        )
        .zIndex(10)
    }

    private var searchField: some View {
        AppSearchField(placeholder: "Search tools", text: $searchText) {
            if let first = searchResults.first {
                searchText = ""
                toolkit.select(first)
            }
        }
        .onExitCommand { searchText = "" }
        .padding(DesignToken.Spacing.small)
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title).appSectionLabel()
            .padding(.horizontal, DesignToken.Spacing.compact)
            .padding(.top, DesignToken.Spacing.card)
            .padding(.bottom, DesignToken.Spacing.tight)
    }

    private func toolRow(_ tool: ToolboxTool) -> some View {
        AppListRow(
            icon: tool.icon,
            title: tool.title,
            trailingText: tool.isAvailable ? nil : String(localized: "Soon"),
            isSelected: tool.showsInSidebar ? toolkit.selection.sidebarHost == tool : toolkit.selection == tool,
            isEnabled: tool.isAvailable,
            help: tool.isAvailable ? tool.title : tool.plannedDetail
        ) {
            searchText = ""
            toolkit.select(tool)
        }
        .id(tool)
    }

    private var detailHeader: some View {
        ToolkitHeaderBar {
            HStack(spacing: DesignToken.Spacing.compact) {
                Image(systemName: toolkit.selection.sidebarHost.icon)
                    .font(Theme.Typography.leadingGlyph)
                    .foregroundColor(.accentColor)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                    Text(toolkit.selection.sidebarHost.title)
                        .font(Theme.Typography.heading)
                    if toolkit.selection.section != .overview {
                        Text(toolkit.selection.section.title)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
            }
        } trailing: {
            AppIconButton(
                systemImage: "questionmark.circle",
                label: "Open LanFi Help",
                tint: .secondary
            ) {
                openWindow(id: "help")
            }
        }
    }

    /// The route comes from the registry (`ToolDescriptor.screen`), so a tool
    /// that shares a screen with another (`Sockets`/`Traffic`) is routed once.
    @ViewBuilder
    private var detail: some View {
        switch toolkit.selection.screen {
        case .overview:
            OverviewDashboardView(
                toolkit: toolkit, meter: meter, speedTest: toolkit.speedTest, selectedBand: $overviewBand,
                selectedChannel: $overviewChannel)
        case .internetCheck:
            InternetCheckToolView(diagnostics: diagnostics, speedTest: toolkit.speedTest, toolkit: toolkit)
        case .ping:
            PingToolView(model: toolkit.ping)
        case .visualTraceroute:
            TracerouteTabsView(
                visual: toolkit.visualTraceroute, mtr: toolkit.mtr, toolkit: toolkit)
        case .speedTest:
            SpeedTestToolView(model: toolkit.speedTest, toolkit: toolkit)
        case .dnsLookup:
            DNSToolView(
                model: toolkit.dns, propagation: toolkit.dnsPropagation,
                benchmark: toolkit.dnsBenchmark, resolverSwitch: toolkit.dnsResolverSwitch,
                toolkit: toolkit)
        case .whoisGeoIP:
            WhoisGeoIPToolView(
                whois: toolkit.whois, geo: toolkit.geoIP,
                opensFromGeoIPAlias: toolkit.selection == .geoIP)
        case .sslCertificate:
            SSLToolView(model: toolkit.ssl)
        case .wifiCalling:
            WiFiCallingToolView(model: toolkit.wifiCalling)
        case .portScan:
            PortScanToolView(model: toolkit.portScan)
        case .natTest:
            NATToolView(model: toolkit.nat)
        case .subnetCalculator:
            SubnetToolView(model: toolkit.subnet)
        case .networkMonitor:
            NetworkMonitorToolView(interfaces: interfaces, toolkit: toolkit, monitor: toolkit.networkMonitor)
        case .uptimeMonitor:
            UptimeToolView(monitor: uptime)
        case .routeMonitor:
            RouteMonitorToolView(monitor: RouteMonitor.shared)
        case .lanScanner:
            LANScannerToolView(model: toolkit.lanScanner, toolkit: toolkit, shelf: toolkit.deviceShelf)
        case .iperf3:
            Iperf3ToolView(model: toolkit.iperf3)
        case .httpTraffic:
            HTTPTrafficToolView(model: toolkit.httpTraffic)
        case .connections:
            ConnectionsToolView(toolkit: toolkit)
        case .advancedTools:
            AdvancedToolsToolView(toolkit: toolkit)
        case .wifiAnalyzer:
            WiFiAnalyzerToolView()
        case .roamingTest:
            RoamingTestToolView(analyzer: analyzer)
        case .knownNetworks:
            KnownNetworksToolView(analyzer: analyzer)
        case .securityWatch:
            SecurityWatchToolView(analyzer: analyzer, monitor: analyzer.monitor)
        case .clientAnalytics:
            ClientAnalyticsToolView(analyzer: analyzer)
        case .siteSurvey:
            SurveyView(analyzer: analyzer, survey: survey)
        case .gpsMap:
            GPSMapToolView(analyzer: analyzer, recorder: toolkit.gpsRecorder, location: toolkit.gpsLocation)
        }
    }
}
