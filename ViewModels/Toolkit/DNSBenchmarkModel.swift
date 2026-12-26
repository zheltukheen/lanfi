import Foundation
import SwiftUI
import LanFiCore

/// Drives the resolver benchmark card on the DNS screen. Read-only: it measures
/// and ranks, and never touches the system resolver setting.
@MainActor
final class DNSBenchmarkModel: ObservableObject {
    @Published private(set) var report: DNSBenchmarkReport?
    @Published private(set) var isRunning = false
    @Published var errorMessage: String?

    private var task: Task<Void, Never>?
    private var runID = 0

    func run() {
        guard !isRunning else { return }
        errorMessage = nil
        report = nil
        isRunning = true
        runID += 1
        let current = runID
        task = Task { [weak self] in
            let report = await DNSBenchmarkService().run(resolvers: DNSBenchmarkResolver.defaults)
            guard let self else { return }
            guard !Task.isCancelled, self.runID == current else { return }
            self.report = report
            guard self.runID == current else { return }
            self.isRunning = false
            self.task = nil
        }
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
}
