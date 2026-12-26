import Foundation
import SwiftUI
import LanFiCore

// MARK: - GeoIP

@MainActor
final class GeoIPToolModel: ObservableObject {
    @Published var query = ""
    @Published private(set) var report: GeoIPReport?
    @Published private(set) var lastWasMyIP = false
    @Published private(set) var isRunning = false
    @Published var errorMessage: String?

    private let lookup: (String?) async throws -> GeoIPReport
    private var task: Task<Void, Never>?
    /// Bumped on start and stop so a cancelled run cannot clear the state of
    /// the run that replaced it.
    private var runID = 0

    init(lookup: @escaping (String?) async throws -> GeoIPReport = { try await GeoIPClient().lookup($0) }) {
        self.lookup = lookup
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
        isRunning = true
        lastWasMyIP = myIP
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
            } catch is CancellationError {
            } catch let error as URLError where error.code == .cancelled {
            } catch {
                guard let self, !Task.isCancelled, self.runID == current else { return }
                self.errorMessage = error.localizedDescription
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
        lastWasMyIP = false
    }
}
