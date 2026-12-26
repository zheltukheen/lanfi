import Foundation
import SwiftUI

@MainActor
final class DiagnosticsViewModel: ObservableObject {
    /// Newest completed run. Menus and live status read only this value.
    @Published private(set) var latest: DiagnosticsReport?
    /// History row chosen in the Internet Check timeline. Nil means follow latest.
    @Published private(set) var selectedID: String?
    @Published private(set) var history: [DiagnosticsReport] = []
    @Published private(set) var unreadHistoryCount = 0
    @Published var historyMessage: String?
    @Published private(set) var isRunning = false
    @Published var autoMonitor = false {
        didSet {
            if autoMonitor {
                startMonitoring()
            } else {
                stopMonitoring()
            }
        }
    }
    @Published var errorMessage: String?

    private let engine: NetworkDiagnosticsEngine
    private let historyStore: DiagnosticsHistoryStore
    private let attachEvidence: (DiagnosticsReport) async -> Void
    private var monitorTask: Task<Void, Never>?
    private var activeRunTask: Task<DiagnosticsReport, Never>?
    private var generation: UInt64 = 0

    init(
        engine: NetworkDiagnosticsEngine = NetworkDiagnosticsEngine(),
        historyStore: DiagnosticsHistoryStore = DiagnosticsHistoryStore(),
        attachEvidence: @escaping (DiagnosticsReport) async -> Void = { report in
            ProblemRecordService.shared.attach(report)
        }
    ) {
        self.engine = engine
        self.historyStore = historyStore
        self.attachEvidence = attachEvidence
        let loaded = historyStore.loadResult()
        history = loaded.reports
        latest = loaded.reports.last
        unreadHistoryCount = loaded.unreadCount
        if let error = loaded.error {
            historyMessage = String(
                format: String(localized: "%lld history entries could not be read: %@"),
                loaded.unreadCount, error.localizedDescription)
        }
    }

    /// What Internet Check shows: selected history row or the latest run.
    var report: DiagnosticsReport? {
        if let selectedID, let selected = history.first(where: { $0.id == selectedID }) {
            return selected
        }
        return latest
    }

    var isViewingHistory: Bool {
        guard let selectedID else { return false }
        return selectedID != latest?.id
    }

    var overall: DiagnosticStatus {
        latest?.overall ?? .pending
    }

    var lastRunText: String {
        guard let latest else { return "Not run yet" }
        return "\(latest.summary) · \(Int(latest.duration * 1000)) ms"
    }

    /// Public round-trip latency from the latest run, for the menu-bar meter.
    var publicLatencyMilliseconds: Int? {
        guard
            let check = latest?.checks.first(where: {
                $0.id == "latency" || $0.title == "Public latency"
            })
        else { return nil }
        let value = check.value.replacingOccurrences(of: " ms", with: "")
        return Double(value).map { Int($0.rounded()) }
    }

    /// Round-trip checks from the latest run shown in the popover.
    var latencyChecks: [DiagnosticCheck] {
        guard let latest else { return [] }
        return latest.checks.filter {
            $0.category == .performance || ($0.category == .dns && $0.value.contains("ms"))
        }
    }

    #if DEBUG
        /// Snapshot harness only: show the synthetic report without touching the
        /// reviewer's stored history.
        func loadDemoReport() {
            latest = DemoData.diagnosticsReport()
            selectedID = nil
            errorMessage = nil
        }
    #endif

    func run(mode: DiagnosticsRunMode = .quick) async {
        guard !isRunning else { return }
        generation &+= 1
        let token = generation
        isRunning = true
        let task = Task { await engine.run() }
        activeRunTask = task
        defer {
            if token == generation {
                isRunning = false
                activeRunTask = nil
            }
        }

        var result = await task.value
        guard token == generation, !Task.isCancelled else { return }
        result.mode = mode
        latest = result
        history.append(result)
        if history.count > 12 { history.removeFirst(history.count - 12) }
        if let selectedID, !history.contains(where: { $0.id == selectedID }) {
            self.selectedID = nil
        }
        if !historyStore.save(history) {
            historyMessage = String(
                format: String(localized: "Could not save the diagnostics history: %@"),
                historyStore.lastError?.localizedDescription ?? "")
        } else {
            historyMessage = nil
            unreadHistoryCount = 0
        }
        // G22: a report that ran after a finding becomes that finding's
        // diagnostics evidence.
        await attachEvidence(result)
        errorMessage = nil
    }

    /// Invalidates and stops the current run without touching the saved latest report.
    func cancelRun() {
        generation &+= 1
        activeRunTask?.cancel()
        activeRunTask = nil
        isRunning = false
    }

    func toggleMonitoring() {
        autoMonitor.toggle()
    }

    func selectHistory(_ item: DiagnosticsReport) {
        guard history.contains(where: { $0.id == item.id }) else { return }
        selectedID = item.id
    }

    func followLatest() {
        selectedID = nil
    }

    func clearHistory() {
        generation &+= 1
        activeRunTask?.cancel()
        activeRunTask = nil
        isRunning = false
        guard historyStore.clear() else {
            historyMessage = String(
                format: String(localized: "Could not clear the diagnostics history: %@"),
                historyStore.lastError?.localizedDescription ?? "")
            return
        }
        history.removeAll()
        latest = nil
        selectedID = nil
        unreadHistoryCount = 0
        historyMessage = nil
    }

    func copyReport() {
        guard let report else { return }
        var lines = [
            "LanFi diagnostics \(report.startedAt.formatted(date: .abbreviated, time: .standard))",
            report.summary,
            "Overall: \(report.overall.label)",
            "",
        ]
        for check in report.checks {
            lines.append("[\(check.status.label)] \(check.title): \(check.value) — \(check.detail)")
        }
        Clipboard.copy(lines: lines)
    }

    private func startMonitoring() {
        monitorTask?.cancel()
        monitorTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled, self.autoMonitor {
                await self.run()
                if Task.isCancelled || !self.autoMonitor { break }
                try? await Task.sleep(nanoseconds: 60_000_000_000)
            }
        }
    }

    private func stopMonitoring() {
        monitorTask?.cancel()
        monitorTask = nil
        cancelRun()
    }
}
