import Foundation

/// Runs the firewall and listener audit on demand from Security Watch.
@MainActor
final class FirewallExposureAuditModel: ObservableObject {
    @Published private(set) var report: FirewallExposureReport?
    @Published private(set) var isRunning = false

    func run() async {
        guard !isRunning else { return }
        isRunning = true
        let result = await FirewallExposureAuditService.run()
        if Task.isCancelled { return }
        report = result
        isRunning = false
    }
}
