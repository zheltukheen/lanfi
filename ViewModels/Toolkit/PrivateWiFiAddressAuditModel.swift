import Foundation

/// Runs the private Wi-Fi address audit on demand from Security Watch.
@MainActor
final class PrivateWiFiAddressAuditModel: ObservableObject {
    @Published private(set) var report: PrivateWiFiReport?
    @Published private(set) var isRunning = false

    func run() async {
        guard !isRunning else { return }
        isRunning = true
        let result = await PrivateWiFiAddressAuditService.run()
        if Task.isCancelled { return }
        report = result
        isRunning = false
    }
}
