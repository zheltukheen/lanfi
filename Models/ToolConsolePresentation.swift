import Foundation

enum ToolConsoleRunStatus: Equatable {
    case idle
    case running
    case completed(exitCode: Int32)
    case timedOut(TimeInterval)
    case cancelled
    case launchFailed(String)
}

/// Pure presentation for one Advanced Tools console: tool name and purpose,
/// availability, current run status, previous result time and output text.
struct ToolConsolePresentation: Equatable {
    let tool: DiagnosticTool?
    let executable: String?
    let arguments: String
    let output: String
    let running: Bool
    let startedAt: Date?
    let finishedAt: Date?
    let lastResult: ToolRunResult?
    let isInstalling: Bool
    let installSucceeded: Bool?
    let installOutput: String?
    let errorMessage: String?

    var titleText: String { tool?.title ?? String(localized: "Unknown tool") }
    var purposeText: String { tool?.description ?? "" }
    var categoryText: String { tool?.category ?? "" }
    var argumentsText: String { arguments }

    /// What the executable field says: the found path, "Not installed" when a
    /// Homebrew package exists, or "Not found" when the utility is simply absent.
    var availabilityText: String {
        if let executable, !executable.isEmpty { return executable }
        if let tool, tool.brewPackage != nil { return String(localized: "Not installed") }
        return String(localized: "Not found")
    }

    var isAvailable: Bool {
        guard let executable else { return false }
        return !executable.isEmpty
    }

    var status: ToolConsoleRunStatus {
        if running { return .running }
        guard let lastResult else { return .idle }
        switch lastResult.outcome {
        case .completed(let exitCode): return .completed(exitCode: exitCode)
        case .launchFailed(let message): return .launchFailed(message)
        case .timedOut(let seconds): return .timedOut(seconds)
        case .cancelled: return .cancelled
        }
    }

    var statusText: String {
        switch status {
        case .idle: return String(localized: "No run yet")
        case .running: return String(localized: "Running…")
        case .completed(let exitCode):
            return String(format: String(localized: "Exit %lld"), exitCode)
        case .timedOut(let seconds):
            return String(format: String(localized: "Timed out after %lld s"), Int(seconds))
        case .cancelled: return String(localized: "Cancelled")
        case .launchFailed: return String(localized: "Launch failed")
        }
    }

    var statusDetailText: String {
        if case .launchFailed(let message) = status { return message }
        return ""
    }

    var lastResultText: String {
        guard let finishedAt else {
            if let startedAt, running {
                return String(
                    format: String(localized: "Started %@"),
                    startedAt.formatted(date: .omitted, time: .standard))
            }
            return String(localized: "No previous result")
        }
        return String(
            format: String(localized: "Last result %@"),
            finishedAt.formatted(date: .abbreviated, time: .standard))
    }

    var outputText: String {
        if running { return String(localized: "Running…") }
        return output.isEmpty ? String(localized: "Run the tool to see output.") : output
    }

    var canCopyOrSave: Bool { !output.isEmpty && !running }

    static func combinedOutput(stdout: String, stderr: String) -> String {
        let parts = [stdout, stderr].filter { !$0.isEmpty }
        return parts.joined(separator: "\n--- stderr ---\n")
    }

    /// Text shown in the console for one finished result. Exit status is shown
    /// beside this text; launch errors, timeouts and cancellation carry their
    /// own sentence and keep any partial output.
    static func outputText(for result: ToolRunResult) -> String {
        let combined = combinedOutput(stdout: result.stdout, stderr: result.stderr)
        switch result.outcome {
        case .completed:
            return combined.isEmpty ? String(localized: "(no output)") : combined
        case .launchFailed(let message):
            return String(format: String(localized: "Failed to start: %@"), message)
        case .timedOut(let seconds):
            let message = String(format: String(localized: "Timed out after %lld s."), Int(seconds))
            return combined.isEmpty ? message : combined + "\n\n" + message
        case .cancelled:
            let message = String(localized: "Run cancelled.")
            return combined.isEmpty ? message : combined + "\n\n" + message
        }
    }
}
