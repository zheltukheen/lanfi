import Foundation

/// Runs the permission doctor on demand. It keeps the last report so the card
/// does not repeat the Bonjour probe on every view redraw.
@MainActor
final class PermissionDoctorModel: ObservableObject {
    @Published private(set) var report: PermissionDoctorReport?
    @Published private(set) var isRunning = false

    func run() async {
        guard !isRunning else { return }
        isRunning = true
        let result = await PermissionDoctorService.run()
        if Task.isCancelled { return }
        report = result
        isRunning = false
    }
}
