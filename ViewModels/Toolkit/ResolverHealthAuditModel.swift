import Foundation

/// Runs the resolver health audit on demand from Security Watch.
@MainActor
final class ResolverHealthAuditModel: ObservableObject {
    @Published private(set) var report: ResolverHealthReport?
    @Published private(set) var isRunning = false

    private var runID = 0

    func run() async {
        guard !isRunning else { return }
        isRunning = true
        runID += 1
        let current = runID
        let result = await ResolverHealthAuditService.run()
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
