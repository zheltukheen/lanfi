import Foundation
import SwiftUI
import LanFiCore

// MARK: - Traceroute

@MainActor
final class TracerouteToolModel: ObservableObject {
    @Published var host = "1.1.1.1"
    @Published var maxHops = 30
    @Published var probes = 1
    @Published var waitSeconds = 2
    @Published var resolveNames = false
    @Published private(set) var result: TracerouteReport?
    @Published private(set) var isRunning = false
    @Published var errorMessage: String?

    private var task: Task<Void, Never>?
    /// Bumped on start and stop so a cancelled run cannot clear the state of
    /// the run that replaced it.
    private var runID = 0

    func run() {
        guard !isRunning else { return }
        guard let target = ToolTarget.parse(host) else {
            errorMessage = String(localized: "Enter a host name or address.")
            return
        }
        AnalysisTarget.shared.remember(target.display)
        errorMessage = nil
        result = nil
        isRunning = true
        let hops = maxHops
        let wait = waitSeconds
        let probeCount = probes
        let resolve = resolveNames
        runID += 1
        let current = runID
        task = Task { [weak self] in
            guard let self else { return }
            do {
                let report = try await SystemTracerouteRunner().trace(
                    host: target.host, maxHops: hops, waitSeconds: wait,
                    probes: probeCount, resolveNames: resolve)
                guard !Task.isCancelled, self.runID == current else { return }
                self.result = report
            } catch is CancellationError {
                // Cancelled by the user; leave the partial state empty.
            } catch {
                guard self.runID == current else { return }
                self.errorMessage = error.localizedDescription
            }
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
        result = nil
        errorMessage = nil
    }
}
