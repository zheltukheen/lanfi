import Foundation

/// Runs the captive-portal diagnosis once per Internet Check that found one.
@MainActor
final class CaptivePortalDoctorModel: ObservableObject {
    @Published private(set) var diagnosis: CaptivePortalDiagnosis?
    @Published private(set) var isRunning = false

    private var task: Task<Void, Never>?

    func run(dnsServers: [String]) async {
        guard !isRunning else { return }
        isRunning = true
        let result = await CaptivePortalDoctor().diagnose(dnsServers: dnsServers)
        if Task.isCancelled { return }
        diagnosis = result
        isRunning = false
    }

    func start(dnsServers: [String]) {
        task?.cancel()
        task = Task { [weak self] in
            await self?.run(dnsServers: dnsServers)
        }
    }

    func reset() {
        task?.cancel()
        task = nil
        diagnosis = nil
        isRunning = false
    }
}
