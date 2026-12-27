import Foundation
import SwiftUI
import LanFiCore

// MARK: - TLS

@MainActor
final class SSLToolModel: ObservableObject {
    @Published var host = "example.com"
    @Published var portText = "443"
    @Published private(set) var report: TLSCertificateReport?
    @Published private(set) var isRunning = false
    @Published var errorMessage: String?
    /// A transport or timeout failure of the inspection itself. It is kept
    /// apart from the certificate verdict shown for a finished report.
    @Published private(set) var failureKind: SSLFailureKind?

    private let inspector: any TLSCertificateInspecting
    private var task: Task<Void, Never>?
    /// Bumped on start and stop so a cancelled run cannot clear the state of
    /// the run that replaced it.
    private var runID = 0

    init(inspector: any TLSCertificateInspecting = URLSessionTLSCertificateInspector()) {
        self.inspector = inspector
    }

    func run() {
        guard !isRunning else { return }
        guard let target = ToolTarget.parse(host) else {
            errorMessage = String(localized: "Enter a host and a port between 1 and 65535.")
            return
        }
        let port: UInt16
        if let embedded = target.port {
            let trimmed = portText.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                portText = String(embedded)
                port = embedded
            } else if trimmed == String(embedded) {
                port = embedded
            } else {
                portText = String(embedded)
                errorMessage = String(
                    localized:
                        "The address contains a different port. The Port field was updated; check it and run again."
                )
                return
            }
        } else {
            let trimmed = portText.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let field = UInt16(trimmed), field > 0 else {
                errorMessage = String(localized: "Enter a host and a port between 1 and 65535.")
                return
            }
            port = field
        }
        errorMessage = nil
        report = nil
        failureKind = nil
        isRunning = true
        runID += 1
        let current = runID
        let endpoint = ToolTarget(host: target.host, port: port)
        AnalysisTarget.shared.remember(endpoint.display)
        let inspector = self.inspector
        task = Task { [weak self] in
            do {
                let inspected = try await inspector.inspect(
                    host: endpoint.host, port: port, timeout: 10)
                guard let self, !Task.isCancelled, self.runID == current else { return }
                self.report = inspected
            } catch is CancellationError {
            } catch let error as URLError where error.code == .cancelled {
            } catch {
                guard let self, !Task.isCancelled, self.runID == current else { return }
                self.errorMessage = error.localizedDescription
                self.failureKind = SSLFailurePresentation.classify(error)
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
        failureKind = nil
    }
}
