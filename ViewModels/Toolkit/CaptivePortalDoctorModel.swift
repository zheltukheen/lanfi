import Foundation

/// Runs the captive-portal diagnosis once per Internet Check that found one.
@MainActor
final class CaptivePortalDoctorModel: ObservableObject {
    @Published private(set) var diagnosis: CaptivePortalDiagnosis?
    @Published private(set) var isRunning = false

    private var task: Task<Void, Never>?
    private var runID = 0

    func run(dnsServers: [String]) async {
        guard !isRunning else { return }
        isRunning = true
        runID += 1
        let current = runID
        let result = await CaptivePortalDoctor().diagnose(dnsServers: dnsServers)
        guard !Task.isCancelled, runID == current else {
            if runID == current { isRunning = false }
            return
        }
        diagnosis = result
        if runID == current { isRunning = false }
    }

    func start(dnsServers: [String]) {
        task?.cancel()
        runID += 1
        task = Task { [weak self] in
            await self?.run(dnsServers: dnsServers)
        }
    }

    func stop() {
        runID += 1
        task?.cancel()
        task = nil
        isRunning = false
    }

    func reset() {
        stop()
        diagnosis = nil
    }
}
