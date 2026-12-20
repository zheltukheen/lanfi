import Foundation

/// Runs the clock sync check on demand from Security Watch.
@MainActor
final class ClockSyncAuditModel: ObservableObject {
    @Published private(set) var report: ClockSyncReport?
    @Published private(set) var isRunning = false

    func run() async {
        guard !isRunning else { return }
        isRunning = true
        let result = await ClockSyncAuditService.run()
        if Task.isCancelled { return }
        report = result
        isRunning = false
    }
}
