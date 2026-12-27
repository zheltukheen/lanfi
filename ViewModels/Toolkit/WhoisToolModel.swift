import Foundation
import SwiftUI
import LanFiCore

// MARK: - Whois

@MainActor
final class WhoisToolModel: ObservableObject {
    @Published var query = "example.com" {
        didSet {
            guard oldValue != query, !isRunning else { return }
            guard report != nil || errorMessage != nil else { return }
            clear()
        }
    }
    @Published private(set) var report: WhoisReport?
    @Published private(set) var isRunning = false
    @Published var errorMessage: String?
    /// When the RDAP answer arrived and which question it answered. The
    /// screen shows these instead of pretending the registration dates and the
    /// lookup time are the same fact.
    @Published private(set) var checkedAt: Date?
    @Published private(set) var resultTarget: String?
    let resultSource = "RDAP"

    private let lookup: (String) async throws -> WhoisReport
    private let clock: () -> Date
    private var task: Task<Void, Never>?
    /// Bumped on start and stop so a cancelled run cannot clear the state of
    /// the run that replaced it.
    private var runID = 0

    init(
        lookup: @escaping (String) async throws -> WhoisReport = { try await WhoisClient().lookup($0) },
        clock: @escaping () -> Date = Date.init
    ) {
        self.lookup = lookup
        self.clock = clock
    }

    func run() {
        guard !isRunning else { return }
        guard let parsed = ToolTarget.parse(query) else {
            errorMessage = String(localized: "Enter a domain or IP address.")
            return
        }
        let target = parsed.host
        errorMessage = nil
        report = nil
        checkedAt = nil
        resultTarget = target
        isRunning = true
        runID += 1
        let current = runID
        AnalysisTarget.shared.remember(parsed.display)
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
    }
}
