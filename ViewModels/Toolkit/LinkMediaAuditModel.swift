import Foundation

/// Runs the link media and MTU audit on demand from Security Watch.
@MainActor
final class LinkMediaAuditModel: ObservableObject {
    @Published private(set) var report: LinkMediaReport?
    @Published private(set) var isRunning = false

    func run() async {
        guard !isRunning else { return }
        isRunning = true
        let result = await LinkMediaAuditService.run()
        if Task.isCancelled { return }
        report = result
        isRunning = false
    }
}
