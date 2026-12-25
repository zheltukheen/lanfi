//
//  MainTableView.swift
//

import LanFiCore
import SwiftUI

struct MainTableView: View {
    @ObservedObject var viewModel: AnalyzerViewModel
    /// Embedded inside the Network Toolkit, which is the app's main window.
    var embedded: Bool = false
    @EnvironmentObject var uiState: AppUIState
    @EnvironmentObject var toolkit: ToolkitViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.openWindow) private var openWindow

    // UI State
    @State private var isResizingPanels = false
    @State private var showingHardwareSpectrum = false
    @State private var showingOfflineCapture = false
    @State private var showingRemoteSensors = false
    @State private var showingScanModes = false

    // Resizable panels — widths and heights survive relaunch.
    @AppStorage(AppSettingsKey.inspectorWidth.rawValue) private var storedInspectorWidth: Double = 300
    @AppStorage(AppSettingsKey.bottomPanelHeight.rawValue) private var storedBottomPanelHeight: Double = 460
    @State private var inspectorDragOffset: CGFloat = 0
    @State private var bottomPanelDragOffset: CGFloat = 0

    // Вычисляемые размеры с ограничениями (min/max)
    var currentInspectorWidth: CGFloat {
        max(250, min(500, CGFloat(storedInspectorWidth) - inspectorDragOffset))
    }

    var currentBottomPanelHeight: CGFloat {
        max(150, min(600, CGFloat(storedBottomPanelHeight) - bottomPanelDragOffset))
    }

    /// What the workspace should say instead of an empty table.
    private var placeholder: WorkspacePlaceholder {
        WorkspacePlaceholderEvaluator.evaluate(
            scanHealth: viewModel.scanHealth,
            visibleCount: viewModel.networks.count,
            totalCount: viewModel.totalNetworkCount,
            hasActiveFilters: viewModel.hasActiveFilters,
            lastScan: viewModel.lastScanDate,
            isSessionLoaded: viewModel.loadedSession != nil,
            scanInterval: viewModel.refreshInterval,
            effectiveScanInterval: viewModel.currentScanInterval,
            isScanning: viewModel.isScanning,
            isAutoScanPaused: viewModel.isAutoScanPaused,
            scanMode: viewModel.passiveScan.mode,
            sessionDate: viewModel.loadedSession?.createdAt
        )
    }

    /// Failure details already fill the empty state; do not draw a second banner.
    private var showsErrorBanner: Bool {
        guard viewModel.errorMessage != nil else { return false }
        if case .scanFailed = placeholder, viewModel.networks.isEmpty { return false }
        return true
    }

    private var showsScanHealthBanner: Bool {
        guard viewModel.scanHealth.requiresBanner else { return false }
        if viewModel.networks.isEmpty {
            switch placeholder {
            case .noPermission, .noWiFiHardware, .scanFailed: return false
            default: break
            }
        }
        return true
    }

    var body: some View {
        VStack(spacing: 0) {

            // 1. TOP ROW: toolbar, then the filter bar that replaced the sidebar
            ToolbarView(
                viewModel: viewModel,
                passiveScan: viewModel.passiveScan,
                showInspector: $uiState.showInspector,
                showingScanModes: $showingScanModes
            )
            FilterBarView(viewModel: viewModel)

            // 2. CONTENT AREA
            // GeometryReader используется один раз для контекста
            GeometryReader { geo in
                VStack(spacing: 0) {

                    // A. TOP SECTION: Table + Inspector
                    HStack(spacing: 0) {
                        // Table Area
                        VStack(spacing: 0) {
                            if let err = viewModel.errorMessage, showsErrorBanner {
                                ErrorBanner(message: err, onClose: { viewModel.errorMessage = nil })
                            }

                            if showsScanHealthBanner {
                                ScanHealthBanner(viewModel: viewModel, health: viewModel.scanHealth)
                            }

                            if let session = viewModel.loadedSession {
                                AppBanner(
                                    Text(
                                        String(
                                            format: String(localized: "Session: %@ · captured %@"),
                                            session.displayName,
                                            session.createdAt.formatted(
                                                date: .abbreviated, time: .shortened)
                                        )
                                    ),
                                    tone: .warning,
                                    icon: "clock.arrow.circlepath",
                                    style: .strip,
                                    actions: {
                                        Button("Resume Live") { viewModel.requestResumeLiveScan() }
                                            .buttonStyle(.link)
                                    }
                                )
                            }

                            VStack(spacing: 0) {
                                if case .staleData = placeholder, !viewModel.networks.isEmpty {
                                    StaleDataBanner(
                                        lastScan: viewModel.lastScanDate,
                                        onRefresh: { viewModel.refresh() })
                                }
                                if case .paused = placeholder, !viewModel.networks.isEmpty {
                                    PausedDataBanner(
                                        lastScan: viewModel.lastScanDate,
                                        onResume: {
                                            if viewModel.loadedSession != nil {
                                                viewModel.requestResumeLiveScan()
                                            } else {
                                                viewModel.resumeAutoScan()
                                            }
                                        },
                                        onRefresh: { viewModel.refresh() })
                                }
                                ZStack {
                                    WiFiTableView(viewModel: viewModel)
                                        .frame(maxWidth: .infinity, maxHeight: .infinity)

                                    if viewModel.networks.isEmpty {
                                        EmptyScanView(
                                            placeholder: placeholder,
                                            onRefresh: { viewModel.refresh() },
                                            onAllowLocation: {
                                                viewModel.requestLocationAuthorization()
                                            },
                                            onOpenSettings: {
                                                viewModel.openSystemLocationSettings()
                                            },
                                            onClearFilters: { viewModel.clearAllFilters() },
                                            onResume: {
                                                if viewModel.loadedSession != nil {
                                                    viewModel.requestResumeLiveScan()
                                                } else {
                                                    viewModel.resumeAutoScan()
                                                }
                                            }
                                        )
                                    }
                                }
                            }
                        }

                        // Inspector Area
                        if uiState.showInspector {
                            // Вертикальный разделитель (Resizer)
                            PanelResizer(
                                axis: .vertical,
                                onChanged: { translation in
                                    if !isResizingPanels { isResizingPanels = true }
                                    self.inspectorDragOffset = translation
                                },
                                onEnded: {
                                    self.storedInspectorWidth = Double(self.currentInspectorWidth)
                                    self.inspectorDragOffset = 0
                                    self.isResizingPanels = false
                                }
                            )
                            .zIndex(10)

                            NetworkInspectorView(viewModel: viewModel)
                                .frame(width: currentInspectorWidth)
                                .background(Theme.Surface.panel)
                                .transition(.move(edge: .trailing))
                        }
                    }

                    // B. BOTTOM SECTION: Tabs + Charts

                    // Горизонтальный разделитель (Resizer)
                    // Тянем вверх -> увеличиваем высоту (инверсия Y)
                    PanelResizer(
                        axis: .horizontal,
                        onChanged: { translation in
                            if !isResizingPanels { isResizingPanels = true }
                            self.bottomPanelDragOffset = translation
                        },
                        onEnded: {
                            self.storedBottomPanelHeight = Double(self.currentBottomPanelHeight)
                            self.bottomPanelDragOffset = 0
                            self.isResizingPanels = false
                        }
                    )
                    .zIndex(20)

                    // Bottom Container
                    VStack(spacing: 0) {

                        // Centered tabs (Insights / Spectrum / History / Raw Data)
                        BottomPanelTabs(selectedTab: $uiState.selectedBottomTab)

                        Divider()

                        // Контент графиков
                        ZStack {
                            Theme.Surface.panel.edgesIgnoringSafeArea(.all)

                            switch WiFiPanel(rawValue: uiState.selectedBottomTab) ?? .overview {
                            case .profile: ProtocolsView(viewModel: viewModel)
                            case .rawData: RawDataView(viewModel: viewModel)
                            case .spectrum: SpectrumView(viewModel: viewModel)
                            case .history: SignalHistoryView(viewModel: viewModel)
                            case .capture: LiveCaptureView(viewModel: viewModel, embedded: true)
                            case .monitor:
                                MonitorView(monitor: viewModel.monitor, gateway: GatewayLatencyMonitor.shared)
                            case .allBands: RFOverviewView(viewModel: viewModel)
                            case .overview: InsightsView(viewModel: viewModel)
                            }
                        }
                        .clipped()
                    }
                    .frame(height: min(currentBottomPanelHeight, max(240, geo.size.height * 0.6)))
                }
            }
        }
        .sheet(isPresented: $showingHardwareSpectrum) {
            HardwareSpectrumView()
        }
        .sheet(isPresented: $showingOfflineCapture) {
            OfflineCaptureView(monitor: viewModel.monitor)
        }
        .sheet(isPresented: $showingRemoteSensors) {
            RemoteSensorsView()
        }
        .sheet(isPresented: $showingScanModes) {
            PassiveScanSheet(scan: viewModel.passiveScan)
        }
        .transaction { transaction in
            if isResizingPanels {
                transaction.disablesAnimations = true
            }
        }
        // Запрос прав при появлении
        .onReceive(NotificationCenter.default.publisher(for: .lanfiSelectBottomTab)) { note in
            if let tab = note.userInfo?["tab"] as? Int, WiFiPanel(rawValue: tab) != nil {
                uiState.selectedBottomTab = tab
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .lanfiShowInspector)) { _ in
            uiState.showInspector = true
        }
        .onReceive(NotificationCenter.default.publisher(for: .lanfiShowWiFiTool)) { note in
            switch note.userInfo?["tool"] as? String {
            case "spectrum": showingHardwareSpectrum = true
            case "analyze": showingOfflineCapture = true
            case "sensors": showingRemoteSensors = true
            case "scanModes": showingScanModes = true
            default: break
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: .lanfiShowToolkit)) { note in
            if let raw = note.userInfo?["tool"] as? String,
                let tool = ToolboxTool(rawValue: raw)
            {
                toolkit.select(tool)
            }
        }
        .textSelection(.enabled)
    }

}

// MARK: - Components

/// Нижняя панель с вкладками, выровненными по центру
