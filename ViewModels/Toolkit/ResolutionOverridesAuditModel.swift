import Foundation

/// Runs the resolution overrides audit on demand from Security Watch.
@MainActor
final class ResolutionOverridesAuditModel: ObservableObject {
    @Published private(set) var report: ResolutionOverridesReport?
    @Published private(set) var isRunning = false

    private var runID = 0

    func run() async {
        guard !isRunning else { return }
        isRunning = true
        runID += 1
        let current = runID
        let result = await ResolutionOverridesAuditService.run()
        guard !Task.isCancelled, runID == current else {
            if runID == current { isRunning = false }
            return
        }
        report = result
        if runID == current { isRunning = false }
    }

    func stop() {
        runID += 1
        isRunning = false
    }

    func clear() {
        stop()
        report = nil
    }
}
