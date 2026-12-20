import Foundation

/// Runs the sharing exposure audit on demand from Security Watch.
@MainActor
final class SharingExposureAuditModel: ObservableObject {
    @Published private(set) var report: SharingExposureReport?
    @Published private(set) var isRunning = false

    func run() async {
        guard !isRunning else { return }
        isRunning = true
        let result = await SharingExposureAuditService.run()
        if Task.isCancelled { return }
        report = result
        isRunning = false
    }
}
