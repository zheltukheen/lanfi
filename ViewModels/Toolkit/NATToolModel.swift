import AppKit
import Foundation
import SwiftUI

@MainActor
final class NATToolModel: ObservableObject {
    @Published var server =
        STUNEndpoint.builtIn.first.map { "\($0.address):\($0.port)" }
        ?? "stun.l.google.com:19302"
    @Published private(set) var report: NATReport?
    @Published private(set) var isRunning = false
    @Published var errorMessage: String?

    private var task: Task<Void, Never>?
    private var runID = 0

    /// Runs the session against the typed server first, then the other built-in
    /// one, so the mapping can be compared without asking the user for two
    /// addresses.
    func run() {
        guard !isRunning else { return }
        guard let primary = STUNEndpoint.parse(server) else {
            errorMessage = STUNError.invalidServer.localizedDescription
            return
        }
        errorMessage = nil
        report = nil
        isRunning = true
        let servers = [primary] + STUNEndpoint.builtIn.filter { $0.address != primary.address }
        runID += 1
        let current = runID
        task = Task { [weak self] in
            let result = await STUNTester(servers: servers).run()
            guard let self else { return }
            guard !Task.isCancelled, self.runID == current else { return }
            self.report = result
            guard self.runID == current else { return }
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
    }

    func copy() {
        guard let report else { return }
        var lines = [
            "LanFi NAT test · \(report.verdict.title)", "",
            "Local: \(report.localEndpoint.label)",
            "External: \(report.externalEndpoint?.label ?? "—")",
            "Mapping: \(report.mapping.label)",
            "Filtering: \(report.filtering.label)",
            "Port preserved: \(report.portPreserved ? "yes" : "no")",
            "",
        ]
        for probe in report.probes {
            lines.append("\(probe.server.label)\t\(probe.answerText)")
        }
        Clipboard.copy(lines: lines)
    }
}
