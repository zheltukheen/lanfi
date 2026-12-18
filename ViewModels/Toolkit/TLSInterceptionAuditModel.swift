import Foundation

/// Runs the TLS interception check on demand from Security Watch.
@MainActor
final class TLSInterceptionAuditModel: ObservableObject {
    @Published private(set) var report: TLSInterceptionReport?
    @Published private(set) var isRunning = false

    func run() async {
        guard !isRunning else { return }
        isRunning = true
        let result = await TLSInterceptionAuditor().run()
        if Task.isCancelled { return }
        report = result
        isRunning = false
    }
}
