#if DEBUG
    import AppKit
    import LanFiCore
    import SwiftUI

    /// Headless UI smoke test: builds the real toolkit view, selects every
    /// screen that ships and forces AppKit to lay it out. It runs before the
    /// app's run loop, so it needs no WindowServer session and is safe in CI.
    /// A crash, a missing environment object or a view that refuses to size
    /// itself exits non-zero.
    @MainActor
    enum AppUISmoke {
        struct EmptySecrets: SecretStoring {
            func value(for account: String) -> String? { nil }
            func save(_ value: String, for account: String) {}
            func delete(for account: String) {}
        }

        static func runFixtures() -> Never {
            _ = NSApplication.shared
            let environment = ProcessInfo.processInfo.environment
            let output = environment["LANFI_UI_PREVIEWS"]
            let size = NSSize(
                width: Double(environment["LANFI_FIXTURE_WIDTH"] ?? "") ?? Theme.Layout.windowMinWidth,
                height: 760)
            let dark = CommandLine.arguments.contains("dark")
            let appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
            let analyzer = AnalyzerViewModel()
            let survey = SurveyViewModel()
            survey.loadDemoProject()
            let diagnostics = DiagnosticsViewModel()
            diagnostics.loadDemoReport()
            let toolkit = ToolkitViewModel()
            let suite = "LanFi.fixture." + UUID().uuidString
            guard let defaults = UserDefaults(suiteName: suite) else { exit(2) }
            let uiState = AppUIState()
            let uptime = UptimeMonitor(startAutomatically: false)
            let host = NSHostingView(
                rootView: NetworkToolkitView(toolkit: toolkit)
                    .environmentObject(diagnostics)
                    .environmentObject(InterfacesViewModel())
                    .environmentObject(uptime)
                    .environmentObject(analyzer)
                    .environmentObject(survey)
                    .environmentObject(uiState)
                    .defaultAppStorage(defaults))
            var records: [[String: Any]] = []
            func check<V: View>(_ name: String, _ view: NSHostingView<V>, valid: Bool) {
                let size = name.hasPrefix("dialog-") ? view.fittingSize : size
                let start = ProcessInfo.processInfo.systemUptime
                view.appearance = appearance
                view.frame = NSRect(origin: .zero, size: size)
                let window = NSWindow(
                    contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
                window.contentView = view
                defer {
                    window.orderOut(nil)
                    window.contentView = nil
                }
                view.layoutSubtreeIfNeeded()
                window.displayIfNeeded()
                view.layoutSubtreeIfNeeded()
                window.displayIfNeeded()
                view.displayIfNeeded()
                let fitting = view.fittingSize
                let path = output.map { "\($0)/\(name).png" }
                if let path { ToolkitSnapshot.writePNG(of: view, to: path) }
                let passed = valid && fitting.width > 0 && fitting.height > 0
                records.append([
                    "route": name, "fixture": "demo", "sha": environment["LANFI_FIXTURE_SHA"] ?? "",
                    "width": size.width, "height": size.height,
                    "scale": view.window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 1,
                    "theme": dark ? "dark" : "light", "language": Locale.preferredLanguages.first ?? "",
                    "layoutWidth": fitting.width, "layoutHeight": fitting.height,
                    "elapsed": ProcessInfo.processInfo.systemUptime - start,
                    "screenshot": path ?? "", "passed": passed,
                ])
            }
            func visit(_ tool: ToolboxTool, _ subroute: String? = nil) {
                toolkit.select(tool, subroute: subroute)
                let name = tool.rawValue + (subroute.map { "-" + $0 } ?? "")
                check(
                    name, host,
                    valid: toolkit.selection == tool && toolkit.currentSubroute == subroute
                        && tool.sidebarHost.showsInSidebar)
            }
            if !CommandLine.arguments.contains("--dialogs-only") {
                for tool in ToolboxTool.allCases { visit(tool) }
                visit(.lanScanner, "scan")
                visit(.internetCheck, "full")
                toolkit.select(.wifiCalling)
                toolkit.wifiCalling.useCustom = true
                check("wifiCalling-custom", host, valid: toolkit.wifiCalling.useCustom)
                toolkit.wifiCalling.useCustom = false
                toolkit.select(.uptimeMonitor)
                for period in UptimePeriod.allCases {
                    uptime.period = period
                    check("uptime-" + period.rawValue, host, valid: uptime.period == period)
                }
                for tool in ToolCatalog.all { visit(.advancedTools, tool.id) }
                toolkit.select(.ping)
                toolkit.ping.transport = .tcp
                toolkit.ping.continuous = true
                check("ping-tcp-continuous", host, valid: toolkit.ping.transport == .tcp && toolkit.ping.continuous)
                toolkit.ping.transport = .icmp
                toolkit.ping.continuous = false
                toolkit.select(.portScan)
                toolkit.portScan.includeUDP = true
                check("portScan-udp", host, valid: toolkit.portScan.includeUDP)
                toolkit.portScan.includeUDP = false
                for section in DNSSection.allCases where section.visit.subroute != nil {
                    visit(.dnsLookup, section.visit.subroute)
                }
                toolkit.select(.ping)
                toolkit.ping.host = ""
                toolkit.ping.run()
                check("ping-invalid", host, valid: toolkit.ping.errorMessage != nil && !toolkit.ping.isRunning)
                toolkit.ping.clear()
                check("ping-cleared", host, valid: toolkit.ping.errorMessage == nil && toolkit.ping.samples.isEmpty)
                let live = analyzer.annotations
                let session = ScanSession(
                    id: UUID(), name: "Fixture", createdAt: Date(timeIntervalSince1970: 1),
                    networks: Array(analyzer.allNetworks.prefix(1)), annotations: [:])
                toolkit.select(.wifiAnalyzer)
                analyzer.loadSession(session)
                if let network = session.networks.first {
                    analyzer.applyBulkAnnotation(alias: "Archive", notes: "", to: [network.id])
                    check(
                        "wifi-archive", host,
                        valid: analyzer.loadedSession?.id == session.id
                            && analyzer.annotations != live && analyzer.annotationStore.annotations == live)
                }
                analyzer.resumeLiveScan()
                check("wifi-live", host, valid: !analyzer.isSessionMode && analyzer.annotations == live)
                analyzer.seedDemoData()
                for panel in WiFiPanel.displayOrder {
                    uiState.selectedBottomTab = panel.rawValue
                    check(
                        "wifi-panel-" + String(panel.rawValue), host,
                        valid: toolkit.selection == .wifiAnalyzer && uiState.selectedBottomTab == panel.rawValue)
                }
                uiState.selectedBottomTab = WiFiPanel.history.rawValue
                for network in analyzer.chartNetworks {
                    analyzer.history.record(network, maxPoints: 2)
                    analyzer.history.record(network, maxPoints: 2)
                }
                for mode in HistoryChartMode.allCases {
                    defaults.set(mode.rawValue, forKey: AppSettingsKey.historyChartMode.rawValue)
                    check(
                        "wifi-history-" + mode.rawValue, host,
                        valid: !analyzer.signalHistory.isEmpty
                            && uiState.selectedBottomTab == WiFiPanel.history.rawValue)
                }
                for tab in NetworkMonitorTab.allCases { visit(.networkMonitor, tab.rawValue) }
                visit(.openConnections, "rules")
                visit(.lanScanner, "devices")
                visit(.speedTest, "history")
            }
            let updater = UpdaterController(startAutomatically: false)
            let checks = UnattendedCheckService(secrets: EmptySecrets(), startAutomatically: false)
            for section in SettingsSection.allCases {
                let page = SettingsView(fixtureSection: section)
                    .environmentObject(analyzer).environmentObject(diagnostics)
                    .environmentObject(updater).environmentObject(checks).environmentObject(toolkit)
                check("settings-" + section.rawValue, NSHostingView(rootView: page), valid: true)
            }
            check("first-run", NSHostingView(rootView: FirstRunView(onAllowLocation: {}, onFinish: {})), valid: true)
            func dialog<V: View>(_ name: String, _ content: V) {
                check(name, NSHostingView(rootView: content.background(Theme.Surface.window)), valid: true)
            }
            dialog("dialog-uptime", UptimeAddTargetView { _, _, _, _ in false })
            dialog("dialog-switch", SwitchPortLookupView(device: nil, gateway: nil) { _, _, _ in })
            dialog("dialog-clients", LiveClientDiscoveryView())
            dialog(
                "dialog-rule",
                BlockRuleEditorSheet(
                    draft: BlockRuleDraft(scope: .remoteHost, value: "example.com")
                ) { _ in nil })
            for source in BlockRuleEditorSheet.Source.allCases where source != .custom {
                dialog(
                    "dialog-rule-" + source.rawValue,
                    BlockRuleEditorSheet(
                        draft: BlockRuleDraft(scope: .process, value: ""), source: source
                    ) { _ in nil })
            }
            let dns = DNSToolView(
                model: toolkit.dns, propagation: toolkit.dnsPropagation, benchmark: toolkit.dnsBenchmark,
                resolverSwitch: toolkit.dnsResolverSwitch, toolkit: toolkit)
            dialog(
                "dialog-dns",
                dns.confirmationSheet(
                    DNSResolverPlan(
                        service: "Wi-Fi", currentServers: [], newServers: ["192.0.2.1"], resolverName: "Demo")))
            dialog("dialog-survey-report", SurveyReportSettingsView(survey: survey))
            dialog("dialog-survey-floors", MultiFloorSurveyView(survey: survey))
            dialog("dialog-survey-blank", BlankPlanSheet(survey: survey))
            dialog("dialog-survey-planning", SurveyPlanningView(survey: survey))
            dialog("dialog-survey-active", SurveyPlanningView(survey: survey, tab: "active"))
            for mode in ScanMode.allCases {
                analyzer.passiveScan.selectMode(mode)
                dialog("dialog-scan-" + mode.rawValue, PassiveScanSheet(scan: analyzer.passiveScan))
            }
            analyzer.passiveScan.selectMode(.active)
            dialog("dialog-spectrum", HardwareSpectrumView())
            dialog("dialog-offline", OfflineCaptureView(monitor: analyzer.monitor))
            dialog("dialog-sensors", RemoteSensorsView())
            dialog("dialog-survey-map", SurveyMapSheet(survey: survey))
            dialog(
                "dialog-survey-bands",
                SurveyBandComparisonView(
                    project: survey.project, samples: survey.project.samples,
                    floorPlan: nil, layer: .signal, requirement: survey.requirement))
            dialog("dialog-survey-snapshots", SurveySnapshotsView(survey: survey))
            dialog("dialog-qr", KnownNetworkQRSheet(ssid: "Demo office", suggestedSecurity: .wpa))
            let observation = ClientObservation(
                mac: "02:00:00:00:00:01", bssid: analyzer.connectedNetwork?.bssid ?? "",
                vendor: "Demo", rssi: -55, frames: 12)
            dialog("dialog-client", ClientDetailView(observation: observation, network: analyzer.connectedNetwork))
            guard
                let data = try? JSONSerialization.data(
                    withJSONObject: records, options: [.prettyPrinted, .sortedKeys])
            else { exit(2) }
            defaults.removePersistentDomain(forName: suite)
            print(String(decoding: data, as: UTF8.self))
            exit(records.allSatisfy { $0["passed"] as? Bool == true } ? 0 : 1)
        }

        static func run() -> Never {
            _ = NSApplication.shared

            var checks: [(String, Bool)] = []
            let toolkit = ToolkitViewModel()
            // Opt-in renders for reviewing the same layout across languages and appearances.
            let output =
                CommandLine.arguments.contains("--demo")
                ? ProcessInfo.processInfo.environment["LANFI_UI_PREVIEWS"] : nil
            let host = NSHostingView(
                rootView:
                    NetworkToolkitView(toolkit: toolkit)
                    .environmentObject(DiagnosticsViewModel())
                    .environmentObject(InterfacesViewModel())
                    .environmentObject(UptimeMonitor())
                    .environmentObject(AnalyzerViewModel())
                    .environmentObject(SurveyViewModel())
                    .environmentObject(AppUIState())
            )
            host.frame = NSRect(x: 0, y: 0, width: Theme.Layout.windowMinWidth, height: 760)
            if let index = CommandLine.arguments.firstIndex(of: "--appearance"),
                index + 1 < CommandLine.arguments.count
            {
                host.appearance = NSAppearance(named: CommandLine.arguments[index + 1] == "dark" ? .darkAqua : .aqua)
            }
            host.layoutSubtreeIfNeeded()

            for tool in ToolboxTool.allCases where tool.isAvailable {
                toolkit.select(tool)
                host.layoutSubtreeIfNeeded()
                if let output {
                    ToolkitSnapshot.writePNG(of: host, to: "\(output)/\(tool.rawValue).png")
                }
                let size = host.fittingSize
                checks.append(
                    (
                        "tool:\(tool.rawValue)",
                        size.width > 0 && size.height > 0
                    ))
            }

            let meter = MenuBarMeterModel.shared
            let analyzer = AnalyzerViewModel()
            let diagnostics = DiagnosticsViewModel()
            let uptime = UptimeMonitor()
            let popover = NSHostingView(
                rootView:
                    MenuBarView(
                        viewModel: analyzer, diagnostics: diagnostics, uptime: uptime,
                        meter: meter, connectivity: ConnectivityWatchdog.shared,
                        route: RouteMonitor.shared
                    )
                    .environmentObject(AppUIState())
                    .environmentObject(ToolkitViewModel())
            )
            popover.frame = NSRect(x: 0, y: 0, width: 320, height: 600)
            popover.layoutSubtreeIfNeeded()
            checks.append(("menu-bar-popover", popover.fittingSize.height > 0))

            let label = NSHostingView(
                rootView: MenuBarLabel(
                    meter: meter, viewModel: analyzer, diagnostics: diagnostics,
                    uptime: uptime, connectivity: ConnectivityWatchdog.shared,
                    route: RouteMonitor.shared))
            label.layoutSubtreeIfNeeded()
            checks.append(("menu-bar-label", label.fittingSize.width > 0))

            let failures = checks.filter { !$0.1 }
            let payload: [String: Any] = [
                "checks": checks.map { ["name": $0.0, "passed": $0.1] },
                "ok": failures.isEmpty,
            ]
            if let data = try? JSONSerialization.data(
                withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]),
                let text = String(data: data, encoding: .utf8)
            {
                print(text)
            }
            exit(failures.isEmpty ? 0 : 1)
        }
    }
#endif
