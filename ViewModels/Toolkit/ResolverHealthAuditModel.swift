import Foundation

/// Runs the resolver health audit on demand from Security Watch.
@MainActor
final class ResolverHealthAuditModel: ObservableObject {
    @Published private(set) var report: ResolverHealthReport?
    @Published private(set) var isRunning = false

    func run() async {
        guard !isRunning else { return }
        isRunning = true
        let result = await ResolverHealthAuditService.run()
        if Task.isCancelled { return }
        report = result
        isRunning = false
    }
}
