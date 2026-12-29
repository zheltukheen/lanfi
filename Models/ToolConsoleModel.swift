import Foundation

typealias ToolRunOperation =
    @Sendable (
        _ executable: String, _ arguments: [String], _ timeout: TimeInterval
    ) async -> ToolRunResult

typealias ToolInstallOperation = @Sendable (_ package: String) async -> ToolInstallResult

/// State of one Advanced Tools console. It lives app-wide keyed by the tool
/// id, so switching the picker or leaving Advanced Tools keeps the arguments,
/// output, previous result and a running task instead of recreating an empty
/// console. A second Run is rejected while a run is active.
@MainActor
final class ToolConsoleModel: ObservableObject {
    let toolID: String
    @Published private(set) var tool: DiagnosticTool?
    @Published var executable: String?
    @Published var arguments = ""
    @Published private(set) var output = ""
    @Published private(set) var running = false
    @Published private(set) var startedAt: Date?
    @Published private(set) var finishedAt: Date?
    @Published private(set) var lastResult: ToolRunResult?
    @Published private(set) var isInstalling = false
    @Published private(set) var installSucceeded: Bool?
    @Published private(set) var installOutput: String?
    @Published var errorMessage: String?

    private let locate: (DiagnosticTool) -> String?
    private let runner: ToolRunOperation
    private let installer: ToolInstallOperation
    private var task: Task<Void, Never>?
    private var runID = 0

    init(
        toolID: String,
        catalog: [DiagnosticTool] = ToolCatalog.all,
        locate: @escaping (DiagnosticTool) -> String? = { ToolRunner.locate($0.candidates) },
        runner: @escaping ToolRunOperation = { executable, arguments, timeout in
            await ToolRunner.run(executable: executable, arguments: arguments, timeout: timeout)
        },
        installer: @escaping ToolInstallOperation = { package in
            await ToolInstaller.install(package: package)
        }
    ) {
        self.toolID = toolID
        self.locate = locate
        self.runner = runner
        self.installer = installer
        tool = catalog.first { $0.id == toolID }
        if let tool {
            executable = locate(tool)
            arguments = tool.arguments.joined(separator: " ")
        }
    }

    func install(_ package: String) {
        guard !isInstalling else { return }
        isInstalling = true
        installSucceeded = nil
        installOutput = nil
        Task {
            let result = await self.installer(package)
            self.isInstalling = false
            self.installSucceeded = result.succeeded
            self.installOutput = result.message
            if let tool {
                self.executable = self.locate(tool)
            }
        }
    }

    /// Starts one run. A running console rejects a second Run so the same tool
    /// cannot be duplicated silently.
    func run() {
        guard !running, let executable else { return }
        running = true
        output = String(localized: "Running…")
        startedAt = Date()
        finishedAt = nil
        lastResult = nil
        errorMessage = nil
        let args = Self.parseArguments(arguments)
        runID += 1
        let current = runID
        task = Task { [weak self] in
            guard let self else { return }
            let result = await self.runner(executable, args, 120)
            guard self.runID == current else { return }
            self.lastResult = result
            self.output = ToolConsolePresentation.outputText(for: result)
            self.finishedAt = Date()
            self.running = false
            self.task = nil
        }
    }

    /// Cancels the active run. The task stays active until the runner reports
    /// the cancelled result with its partial output.
    func stop() {
        guard running else { return }
        task?.cancel()
    }

    /// Writes the visible output to a file. Returns the localized error and
    /// keeps it in `errorMessage` when the write fails.
    @discardableResult
    func saveOutput(to url: URL) -> String? {
        do {
            try output.write(to: url, atomically: true, encoding: .utf8)
            errorMessage = nil
            return nil
        } catch {
            let message = String(
                format: String(localized: "Could not save output: %@"),
                error.localizedDescription)
            errorMessage = message
            return message
        }
    }

    static func parseArguments(_ value: String) -> [String] {
        var result: [String] = []
        var current = ""
        var quoted = false
        for character in value {
            if character == "\"" {
                quoted.toggle()
            } else if character == " " && !quoted {
                if !current.isEmpty {
                    result.append(current)
                    current = ""
                }
            } else {
                current.append(character)
            }
        }
        if !current.isEmpty { result.append(current) }
        return result
    }
}

/// One console model per Advanced Tools entry for the whole app session.
@MainActor
final class ToolConsoleStore {
    static let shared = ToolConsoleStore()

    private var models: [String: ToolConsoleModel] = [:]

    func model(for id: String) -> ToolConsoleModel {
        if let existing = models[id] { return existing }
        let model = ToolConsoleModel(toolID: id)
        models[id] = model
        return model
    }
}
