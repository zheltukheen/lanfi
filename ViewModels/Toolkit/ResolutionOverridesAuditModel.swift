import Foundation

/// Runs the resolution overrides audit on demand from Security Watch.
@MainActor
final class ResolutionOverridesAuditModel: ObservableObject {
    @Published private(set) var report: ResolutionOverridesReport?
    @Published private(set) var isRunning = false

    func run() async {
        guard !isRunning else { return }
        isRunning = true
        let result = await ResolutionOverridesAuditService.run()
        if Task.isCancelled { return }
        report = result
        isRunning = false
    }
}
