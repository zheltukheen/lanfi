import AppKit
import Foundation
import SwiftUI

@MainActor
final class NATToolModel: ObservableObject {
    @Published var server =
        STUNEndpoint.builtIn.first.map { "\($0.address):\($0.port)" }
        ?? "stun.l.google.com:19302"
    @Published private(set) var report: NATReport?
    @Published private(set) var isRunning = false
    @Published var errorMessage: String?

    private let runner: @Sendable ([STUNEndpoint]) async -> NATReport

    init(runner: @escaping @Sendable ([STUNEndpoint]) async -> NATReport = { await STUNTester(servers: $0).run() }) {
        self.runner = runner
    }

    private var task: Task<Void, Never>?
    private var runID = 0

    /// Runs the session against the typed server first, then the other built-in
    /// one, so the mapping can be compared without asking the user for two
    /// addresses.
    @discardableResult
    func run() -> Task<Void, Never>? {
        guard !isRunning else { return nil }
        guard let primary = STUNEndpoint.parse(server) else {
            errorMessage = STUNError.invalidServer.localizedDescription
            return nil
        }
        errorMessage = nil
        report = nil
        isRunning = true
        let servers = [primary] + STUNEndpoint.builtIn.filter { $0.address != primary.address }
        runID += 1
        let current = runID
        let runner = self.runner
        task = Task { [weak self] in
            let result = await runner(servers)
            guard let self else { return }
            guard !Task.isCancelled, self.runID == current else { return }
            self.report = result
            guard self.runID == current else { return }
            self.isRunning = false
            self.task = nil
        }
        return task
    }

    func stop() {
        runID += 1
        task?.cancel()
        task = nil
        isRunning = false
    }

    func clear() {
        stop()
        report = nil
        errorMessage = nil
    }

    func copy(selectedProbeID: String? = nil, scope: NATCopyScope = .report) {
        guard let report else { return }
        Clipboard.copy(
            NATReportPresentation.copyText(
                report: report, selectedProbeID: selectedProbeID, scope: scope))
    }
}
