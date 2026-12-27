import Foundation
import SwiftUI
import LanFiCore

// MARK: - GeoIP

@MainActor
final class GeoIPToolModel: ObservableObject {
    @Published var query = "" {
        didSet {
            guard oldValue != query, !isRunning else { return }
            guard lastWasMyIP || report != nil || errorMessage != nil else { return }
            clear()
        }
    }
    @Published private(set) var report: GeoIPReport?
    @Published private(set) var lastWasMyIP = false
    @Published private(set) var isRunning = false
    @Published var errorMessage: String?
    @Published private(set) var checkedAt: Date?
    @Published private(set) var resultTarget: String?
    let resultSource = "ipwho.is"

    private let lookup: (String?) async throws -> GeoIPReport
    private let clock: () -> Date
    private var task: Task<Void, Never>?
    /// Bumped on start and stop so a cancelled run cannot clear the state of
    /// the run that replaced it.
    private var runID = 0

    init(
        lookup: @escaping (String?) async throws -> GeoIPReport = { try await GeoIPClient().lookup($0) },
        clock: @escaping () -> Date = Date.init
    ) {
        self.lookup = lookup
        self.clock = clock
    }

    func run(myIP: Bool = false) {
        guard !isRunning else { return }
        let target: String?
        if myIP {
            target = nil
        } else {
            guard let parsed = ToolTarget.parse(query) else {
                errorMessage = String(localized: "Enter an IP address or hostname.")
                return
            }
            target = parsed.host
        }
        errorMessage = nil
        report = nil
        checkedAt = nil
        isRunning = true
        lastWasMyIP = myIP
        resultTarget = target
        runID += 1
        let current = runID
        if let target, let parsed = ToolTarget.parse(target) {
            AnalysisTarget.shared.remember(parsed.display)
        }
        let lookup = self.lookup
        task = Task { [weak self] in
            do {
                let result = try await lookup(target)
                guard let self, !Task.isCancelled, self.runID == current else { return }
                self.report = result
                self.checkedAt = self.clock()
                self.resultTarget = target
            } catch is CancellationError {
            } catch let error as URLError where error.code == .cancelled {
            } catch {
                guard let self, !Task.isCancelled, self.runID == current else { return }
                self.errorMessage = error.localizedDescription
                self.checkedAt = self.clock()
                self.resultTarget = target
            }
            guard let self, self.runID == current else { return }
            self.isRunning = false
            self.task = nil
        }
    }

    func stop() {
        runID += 1
        task?.cancel()
        task = nil
        isRunning = false
    }

    func clear() {
        stop()
        report = nil
        errorMessage = nil
        checkedAt = nil
        resultTarget = nil
        lastWasMyIP = false
    }

    /// Opening the shared screen through the GeoIP alias must not reveal a
    /// previously stored public IP result. It also does not start a lookup.
    func discardMyIPResultIfNeeded() {
        guard lastWasMyIP, !isRunning else { return }
        clear()
    }
}
