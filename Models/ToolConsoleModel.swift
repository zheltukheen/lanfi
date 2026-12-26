import Foundation

/// State of one Advanced Tools console. It lives app-wide keyed by the tool
/// id, so switching the picker or leaving Advanced Tools keeps the arguments,
/// output and running task instead of recreating an empty console.
@MainActor
final class ToolConsoleModel: ObservableObject {
    let toolID: String
    @Published private(set) var tool: DiagnosticTool?
    @Published var executable: String?
    @Published var arguments = ""
    @Published private(set) var output = ""
    @Published private(set) var running = false
    @Published private(set) var startedAt: Date?
    @Published private(set) var isInstalling = false
    @Published private(set) var installSucceeded: Bool?
    @Published private(set) var installOutput: String?

    init(
        toolID: String,
        catalog: [DiagnosticTool] = ToolCatalog.all,
        locate: (DiagnosticTool) -> String? = { ToolRunner.locate($0.candidates) }
    ) {
        self.toolID = toolID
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
            let result = await ToolInstaller.install(package: package)
            self.isInstalling = false
            self.installSucceeded = result.succeeded
            self.installOutput = result.message
            if let tool {
                self.executable = ToolRunner.locate(tool.candidates)
            }
        }
    }

    func run() {
        guard !running, let executable else { return }
        running = true
        output = String(localized: "Running…")
        startedAt = Date()
        let args = Self.parseArguments(arguments)
        Task {
            let text = await ToolRunner.run(executable: executable, arguments: args)
            self.output = text
            self.running = false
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
