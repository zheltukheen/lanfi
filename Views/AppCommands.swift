import SwiftUI
import AppKit
import UniformTypeIdentifiers

struct LanFiCommands: Commands {
    @Environment(\.openWindow) private var openWindow

    @ObservedObject var viewModel: AnalyzerViewModel
    @ObservedObject var uiState: AppUIState
    @ObservedObject var updater: UpdaterController
    @ObservedObject var diagnostics: DiagnosticsViewModel
    @ObservedObject var survey: SurveyViewModel

    var body: some Commands {
        CommandGroup(after: .sidebar) {
            Button("Command Palette…") {
                NotificationCenter.default.post(name: .lanfiShowCommandPalette, object: nil)
            }
            .keyboardShortcut("k", modifiers: .command)
        }

        CommandGroup(replacing: .appInfo) {
            Button("About LanFi") {
                openWindow(id: "about")
            }
            Button("Check for Updates…") {
                updater.checkForUpdates()
            }
            .disabled(!updater.canCheckForUpdates)
        }

        CommandMenu("Scan") {
            Button("Refresh Now") {
                viewModel.refresh()
            }
            .keyboardShortcut("r")

            Divider()

            Picker(
                "Scan Interval",
                selection: Binding(
                    get: { viewModel.refreshInterval },
                    set: { viewModel.updateRefreshInterval(to: $0) }
                )
            ) {
                Text("1s").tag(1.0)
                Text("3s").tag(3.0)
                Text("5s").tag(5.0)
                Text("10s").tag(10.0)
                Text("30s").tag(30.0)
            }
            Button("Custom Interval…") {
                uiState.customIntervalText = String(Int(viewModel.refreshInterval))
                uiState.showingCustomIntervalAlert = true
            }

            Divider()

            Toggle("2.4 GHz", isOn: $viewModel.filterBand24)
            Toggle("5 GHz", isOn: $viewModel.filterBand5)
            Toggle("6 GHz", isOn: $viewModel.filterBand6)
            Picker("Min Signal", selection: $viewModel.minSignalThreshold) {
                Text("-90 dBm").tag(-90.0)
                Text("-80 dBm").tag(-80.0)
                Text("-70 dBm").tag(-70.0)
                Text("-60 dBm").tag(-60.0)
                Text("-50 dBm").tag(-50.0)
            }
            Button("Clear Quick Filters") {
                viewModel.clearQuickFilters()
            }
            Button("Search Networks…") {
                NotificationCenter.default.post(name: .lanfiFocusSearch, object: nil)
            }
            .keyboardShortcut("f")
        }

        CommandMenu("Layout") {
            Button("Wi-Fi Analyzer") {
                NotificationCenter.default.post(
                    name: .lanfiShowToolkit, object: nil,
                    userInfo: ["tool": ToolboxTool.wifiAnalyzer.rawValue])
            }
            .keyboardShortcut("t", modifiers: [.command, .shift])

            Divider()

            Picker("Group By", selection: $viewModel.groupMode) {
                ForEach(NetworkGroupMode.allCases) { mode in
                    Text(mode.title).tag(mode)
                }
            }
            Picker("Signal Unit", selection: $viewModel.signalDisplayMode) {
                ForEach(SignalDisplayMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            Toggle("Highlight Connected Network", isOn: $viewModel.highlightConnectedNetworks)

            Divider()

            Toggle("Show Inspector", isOn: $uiState.showInspector)
                .keyboardShortcut("i", modifiers: [.command, .option])

            Menu("Workspace Profiles") {
                ForEach(viewModel.workspaceProfiles) { profile in
                    Button(profile.name) { viewModel.applyWorkspaceProfile(profile) }
                }
                if !viewModel.workspaceProfiles.isEmpty { Divider() }
                Button("Save Workspace…") { viewModel.promptSaveWorkspaceProfile() }
            }

            Menu("Column Profiles") {
                ForEach(viewModel.columnProfiles) { profile in
                    Button(profile.name) { viewModel.applyColumnProfile(profile) }
                }
                if !viewModel.columnProfiles.isEmpty { Divider() }
                Button("Save Current Profile…") { viewModel.promptSaveColumnProfile() }
                Button("Reset Columns") { viewModel.resetColumnsToDefault() }
            }

            Divider()

            Picker(
                "Bottom Panel",
                selection: Binding(
                    get: { uiState.selectedBottomTab },
                    set: { showPanel($0) }
                )
            ) {
                Text("Overview").tag(0)
                Text("Profile").tag(1)
                Text("Raw Data").tag(3)
                Text("All Bands").tag(9)
                Text("Spectrum").tag(4)
                Text("History").tag(5)
                Text("Capture").tag(7)
                Text("Monitor").tag(8)
            }

            Button("Show Overview") { showPanel(0) }
                .keyboardShortcut("1", modifiers: [.command])
            Button("Show Profile") { showPanel(1) }
                .keyboardShortcut("2", modifiers: [.command])
            Button("Show Network Monitor") {
                NotificationCenter.default.post(
                    name: .lanfiShowToolkit, object: nil,
                    userInfo: ["tool": ToolboxTool.networkMonitor.rawValue])
            }
            .keyboardShortcut("3", modifiers: [.command])
            Button("Show Raw Data") { showPanel(3) }
                .keyboardShortcut("4", modifiers: [.command])
            Button("Show Spectrum") { showPanel(4) }
                .keyboardShortcut("5", modifiers: [.command])
            Button("Show History") { showPanel(5) }
                .keyboardShortcut("6", modifiers: [.command])
            Button("Show Monitor") { showPanel(8) }
                .keyboardShortcut("8", modifiers: [.command])
            Button("Show All Bands") { showPanel(9) }
                .keyboardShortcut("9", modifiers: [.command])
            Button("Show Internet Check") {
                NotificationCenter.default.post(
                    name: .lanfiShowToolkit, object: nil,
                    userInfo: ["tool": ToolboxTool.internetCheck.rawValue])
            }
            .keyboardShortcut("7", modifiers: [.command])
        }

        CommandMenu("Data") {
            Button("Save Session…") {
                viewModel.promptSaveSession()
            }
            Button("Open Session…") {
                viewModel.promptOpenSession()
            }
            Button("Import External Scan…") {
                viewModel.importExternalScan()
            }
            Button("Import Scan from URL…") {
                viewModel.promptImportExternalScanURL()
            }
            if viewModel.isSessionMode {
                Button("Resume Live Scan") {
                    viewModel.resumeLiveScan()
                }
            }

            Divider()

            Button("Save Scan Snapshot…") {
                ScanSnapshotActions.promptSave(networks: viewModel.networks)
            }
            Button("Compare Snapshots…") {
                openWindow(id: "snapshots")
            }
            Button("Compare Networks…") {
                openWindow(id: "compare")
            }
            Button("Decoded Field Catalogue…") {
                openWindow(id: "fields")
            }

            Divider()

            Button("Export CSV…") {
                viewModel.exportCSV()
            }
            .keyboardShortcut("e", modifiers: [.command, .shift])
            Button("Export CSV (All Decoded Fields)…") {
                viewModel.exportDecodedFieldsCSV()
            }
            Button("Export JSON…") {
                viewModel.exportJSON()
            }
            Button("Export PCAP (Synthetic Beacons)…") {
                viewModel.exportPCAP()
            }
            Button("Export PCAPNG (Synthetic Beacons)…") {
                viewModel.exportPCAPNG()
            }

            Divider()

            Button("Export Combined Report…") {
                exportCombinedReport()
            }
            .keyboardShortcut("e", modifiers: [.command, .option])

            Button("Export Combined Report as PDF…") {
                exportCombinedReportPDF()
            }

            Button("Export Combined Report as Markdown…") {
                exportCombinedReportMarkdown()
            }

            Button("Export Anonymized Report as Markdown…") {
                exportCombinedReportMarkdown(anonymized: true)
            }

            Divider()

            Button("Export Filter Profile…") {
                viewModel.exportFilterProfile()
            }
            Button("Import Filter Profile…") {
                viewModel.importFilterProfile()
            }
        }

        CommandGroup(replacing: .help) {
            Button("LanFi Help") {
                openWindow(id: "help")
            }
            .keyboardShortcut("?", modifiers: [.command])
            Button("Keyboard Shortcuts") {
                openWindow(id: "help")
            }
        }
    }

    /// One HTML file with the scan, survey, security findings, diagnostics,
    /// speed history and monitor events — the handover document.
    private func combinedReport() -> CombinedReport {
        CombinedReportBuilder.make(
            networks: viewModel.networks,
            analysis: viewModel.analysis,
            survey: survey.project,
            diagnostics: diagnostics.report,
            speedTests: ThroughputHistoryStore().load(),
            events: viewModel.monitor.events,
            monitorSamples: viewModel.monitor.samples,
            annotations: viewModel.annotations
        )
    }

    private func exportCombinedReport() {
        let report = combinedReport()
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.html]
        panel.nameFieldStringValue = "LanFi-report-\(Self.dateStamp()).html"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try CombinedReportExporter.html(for: report)
                .write(to: url, atomically: true, encoding: .utf8)
        } catch {
            let alert = NSAlert()
            alert.messageText = String(localized: "Could not export the report")
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    /// G34: the same report as plain Markdown, optionally with SSIDs, BSSIDs
    /// and MAC addresses replaced by stable labels.
    private func exportCombinedReportMarkdown(anonymized: Bool = false) {
        let report = combinedReport()
        let panel = NSSavePanel()
        panel.allowedContentTypes = [UTType(filenameExtension: "md") ?? .plainText]
        panel.nameFieldStringValue =
            "LanFi-report-\(Self.dateStamp())\(anonymized ? "-anonymized" : "").md"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try CombinedReportMarkdownExporter.markdown(for: report, anonymize: anonymized)
                .write(to: url, atomically: true, encoding: .utf8)
        } catch {
            let alert = NSAlert()
            alert.messageText = String(localized: "Could not export the Markdown report")
            alert.informativeText = error.localizedDescription
            alert.runModal()
        }
    }

    private func exportCombinedReportPDF() {
        let report = combinedReport()
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.nameFieldStringValue = "LanFi-report-\(Self.dateStamp()).pdf"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        Task {
            do {
                let data = try await CombinedReportPDFExporter.pdf(for: report)
                try data.write(to: url)
            } catch {
                let alert = NSAlert()
                alert.messageText = String(localized: "Could not export the PDF")
                alert.informativeText = error.localizedDescription
                alert.runModal()
            }
        }
    }

    private static func dateStamp() -> String {
        TimeFormat.day.string(from: Date())
    }

    /// Bottom panels live inside the Wi-Fi analyzer workspace, so opening one
    /// also brings that tool forward.
    private func showPanel(_ index: Int) {
        NotificationCenter.default.post(
            name: .lanfiShowToolkit, object: nil,
            userInfo: ["tool": ToolboxTool.wifiAnalyzer.rawValue])
        uiState.selectedBottomTab = index
    }
}
