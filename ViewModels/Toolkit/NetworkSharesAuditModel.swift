import Foundation

/// Runs the mounted network shares audit on demand from Security Watch.
@MainActor
final class NetworkSharesAuditModel: ObservableObject {
    @Published private(set) var report: NetworkSharesReport?
    @Published private(set) var isRunning = false

    func run() async {
        guard !isRunning else { return }
        isRunning = true
        let result = await NetworkSharesAuditService.run()
        if Task.isCancelled { return }
        report = result
        isRunning = false
    }
}
