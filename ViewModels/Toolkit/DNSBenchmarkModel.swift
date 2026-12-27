import Foundation
import SwiftUI
import LanFiCore

/// Drives the resolver benchmark panel on the DNS screen. Read-only: it
/// measures and ranks, and never touches the system resolver setting.
@MainActor
final class DNSBenchmarkModel: ObservableObject {
    enum Phase: Equatable, Sendable {
        case idle
        case running
        case finished
        case failed(String)
    }

    @Published private(set) var report: DNSBenchmarkReport?
    @Published private(set) var isRunning = false
    @Published private(set) var phase: Phase = .idle
    @Published var errorMessage: String?

    private var task: Task<Void, Never>?
    private var runID = 0

    /// Test seam: the real benchmark service by default.
    var runner: @Sendable () async throws -> DNSBenchmarkReport = {
        await DNSBenchmarkService().run(resolvers: DNSBenchmarkResolver.defaults)
    }

    func run() {
        guard !isRunning else { return }
        errorMessage = nil
        report = nil
        phase = .running
        isRunning = true
        runID += 1
        let current = runID
        let runner = self.runner
        task = Task { [weak self] in
            let outcome: Result<DNSBenchmarkReport, Error>
            do {
                outcome = .success(try await runner())
            } catch {
                outcome = .failure(error)
            }
            guard let self else { return }
            guard !Task.isCancelled, self.runID == current else { return }
            switch outcome {
            case .success(let report):
                self.report = report
                self.phase = .finished
            case .failure(let error):
                self.errorMessage = error.localizedDescription
                self.phase = .failed(error.localizedDescription)
            }
            self.isRunning = false
            self.task = nil
        }
    }

    func stop() {
        runID += 1
        task?.cancel()
        task = nil
        isRunning = false
        if case .running = phase { phase = report == nil ? .idle : .finished }
    }

    func clear() {
        stop()
        report = nil
        errorMessage = nil
        phase = .idle
    }
}
