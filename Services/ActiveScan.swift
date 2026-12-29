import Foundation

/// Owns the current scan and its deferred replacement. A cancelled radio call
/// may still return, but only its owner may consume the deferred request.
@MainActor
final class ActiveScan {
    private var task: Task<Void, Never>?
    private var owner: UUID?
    private var deferred = false

    var isRunning: Bool { task != nil }

    func invalidate() {
        owner = nil
        deferred = false
        task?.cancel()
        task = nil
    }

    func deferReplacement() {
        guard let task else { return }
        deferred = true
        task.cancel()
    }

    @discardableResult
    func start(
        scanner: any WiFiScanning, context: ScanContext,
        publish: @escaping (Result<ScanOutcome, Error>) -> Void,
        finish: @escaping (Bool) -> Void
    ) -> Task<Void, Never>? {
        guard task == nil else { return nil }
        let id = UUID()
        owner = id
        let run = Task { [weak self] in
            let result: Result<ScanOutcome, Error>
            do {
                result = .success(try await scanner.scan(context: context))
            } catch {
                result = .failure(error)
            }
            guard let self, self.owner == id else { return }
            if !Task.isCancelled, !(result.failureIsCancellation) {
                publish(result)
            }
            guard self.owner == id else { return }
            let replace = self.deferred
            self.owner = nil
            self.deferred = false
            self.task = nil
            finish(replace)
        }
        task = run
        return run
    }
}

private extension Result where Failure == Error {
    var failureIsCancellation: Bool {
        if case .failure(is CancellationError) = self { return true }
        return false
    }
}
