import Foundation

/// Runs the encrypted DNS audit on demand from Security Watch.
@MainActor
final class EncryptedDNSAuditModel: ObservableObject {
    @Published private(set) var report: EncryptedDNSReport?
    @Published private(set) var isRunning = false

    func run() async {
        guard !isRunning else { return }
        isRunning = true
        let result = await EncryptedDNSAuditService.run()
        if Task.isCancelled { return }
        report = result
        isRunning = false
    }
}
