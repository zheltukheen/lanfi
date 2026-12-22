#if DEBUG
    import AppKit
    import SwiftUI

    /// Headless UI smoke test: builds the real toolkit view, selects every
    /// screen that ships and forces AppKit to lay it out. It runs before the
    /// app's run loop, so it needs no WindowServer session and is safe in CI.
    /// A crash, a missing environment object or a view that refuses to size
    /// itself exits non-zero.
    @MainActor
    enum AppUISmoke {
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
