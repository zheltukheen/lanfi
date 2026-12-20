import Foundation

/// Runs the configuration profiles audit on demand from Security Watch.
@MainActor
final class ConfigurationProfilesAuditModel: ObservableObject {
    @Published private(set) var report: ConfigurationProfilesReport?
    @Published private(set) var isRunning = false

    func run() async {
        guard !isRunning else { return }
        isRunning = true
        let result = await ConfigurationProfilesAuditService.run()
        if Task.isCancelled { return }
        report = result
        isRunning = false
    }
}
