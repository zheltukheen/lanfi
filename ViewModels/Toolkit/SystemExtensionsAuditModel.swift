import Foundation

/// Runs the system extensions audit on demand from Security Watch.
@MainActor
final class SystemExtensionsAuditModel: ObservableObject {
    @Published private(set) var report: SystemExtensionsReport?
    @Published private(set) var isRunning = false

    func run() async {
        guard !isRunning else { return }
        isRunning = true
        let result = await SystemExtensionsAuditService.run()
        if Task.isCancelled { return }
        report = result
        isRunning = false
    }
}
