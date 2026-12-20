import Foundation

/// Runs the VPN and split-DNS routing audit on demand from Security Watch.
@MainActor
final class VPNRoutingAuditModel: ObservableObject {
    @Published private(set) var report: VPNRoutingReport?
    @Published private(set) var isRunning = false

    func run() async {
        guard !isRunning else { return }
        isRunning = true
        let result = await VPNRoutingAuditService.run()
        if Task.isCancelled { return }
        report = result
        isRunning = false
    }
}
