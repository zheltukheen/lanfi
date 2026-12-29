import LanFiCore
import Foundation
import SwiftUI

// MARK: - iperf3

@MainActor
final class Iperf3ToolModel: ObservableObject {
    @Published var host = "192.168.1.10"
    @Published var portText = "5201"
    @Published var duration = 10
    @Published var direction: Iperf3Direction = .upload
    @Published private(set) var report: Iperf3Report?
    @Published private(set) var isRunning = false
    @Published private(set) var savedServers: [Iperf3Server] = []
    @Published private(set) var history: [Iperf3Measurement] = []
    @Published var selectedHistoryID: UUID?
    @Published private(set) var executable: String?
    @Published private(set) var isInstalling = false
    @Published private(set) var installSucceeded: Bool?
    @Published private(set) var installOutput: String?
    @Published var errorMessage: String?

    private let historyStore: Iperf3HistoryStore
    private let runner: any Iperf3Running
    private let defaults: UserDefaults
    private let executableProvider: () -> String?
    private let installer: @Sendable () async -> ToolInstallResult
    private let serversKey = AppSettingsKey.iperf3Servers.rawValue
    private var task: Task<Void, Never>?
    /// Bumped on start and stop so a cancelled run cannot clear the state of
    /// the run that replaced it or append to the history.
    private var runID = 0
    private var installID = 0

    var isInstalled: Bool { executable != nil }
    var newestFirst: [Iperf3Measurement] { Array(history.reversed()) }

    init(
        runner: any Iperf3Running = Iperf3Runner(),
        historyStore: Iperf3HistoryStore = Iperf3HistoryStore(),
        defaults: UserDefaults = .standard,
        executableProvider: @escaping () -> String? = { Iperf3Runner.locate() },
        installer: @escaping @Sendable () async -> ToolInstallResult = {
            await ToolInstaller.install(package: "iperf3")
        }
    ) {
        self.runner = runner
        self.historyStore = historyStore
        self.defaults = defaults
        self.executableProvider = executableProvider
        self.installer = installer
        self.executable = executableProvider()
        history = (try? historyStore.load()) ?? []
        if let data = defaults.data(forKey: serversKey),
            let servers = try? JSONDecoder().decode([Iperf3Server].self, from: data)
        {
            savedServers = servers
        }
    }

    func saveCurrentServer() {
        guard let endpoint = resolveEndpoint() else { return }
        errorMessage = nil
        AnalysisTarget.shared.remember(
            ToolTarget(host: endpoint.host, port: endpoint.port).display)
        savedServers.removeAll { $0.host == endpoint.host && $0.port == endpoint.port }
        savedServers.insert(
            Iperf3Server(name: endpoint.host, host: endpoint.host, port: endpoint.port), at: 0)
        if savedServers.count > 12 { savedServers.removeLast(savedServers.count - 12) }
        persistServers()
    }

    func applyServer(_ server: Iperf3Server) {
        host = server.host
        portText = String(server.port)
    }

    func removeServer(_ server: Iperf3Server) {
        savedServers.removeAll { $0.id == server.id }
        persistServers()
    }

    func clearHistory() {
        history = []
        selectedHistoryID = nil
        historyStore.clear()
    }

    /// Installs the Homebrew formula and refreshes `isInstalled`, so the Run
    /// button becomes available without relaunching the app. Installation has
    /// its own lifecycle: a cancelled or superseded install never changes a
    /// measurement or clears a newer install result.
    func install() {
        guard !isInstalling else { return }
        isInstalling = true
        installSucceeded = nil
        installOutput = nil
        installID += 1
        let current = installID
        Task { [weak self] in
            guard let self else { return }
            let result = await self.installer()
            guard self.installID == current else { return }
            self.executable = self.executableProvider()
            self.isInstalling = false
            self.installSucceeded = result.succeeded && self.executable != nil
            self.installOutput = result.message
            if self.isInstalled { self.errorMessage = nil }
        }
    }

    private func persistServers() {
        if let data = try? JSONEncoder().encode(savedServers) {
            defaults.set(data, forKey: serversKey)
        }
    }

    private func record(_ report: Iperf3Report) {
        history.append(Iperf3Measurement(report: report))
        if history.count > 50 { history.removeFirst(history.count - 50) }
        try? historyStore.save(history)
    }

    /// Resolves the draft into the endpoint that a run will actually contact.
    /// A port embedded in the address wins; a conflicting Port field is
    /// corrected in place and the user must confirm it with a second Run.
    private func resolveEndpoint() -> (host: String, port: UInt16)? {
        guard let parsed = ToolTarget.parse(host) else {
            errorMessage = String(localized: "Enter a host and a port between 1 and 65535.")
            return nil
        }
        let trimmedPort = portText.trimmingCharacters(in: .whitespacesAndNewlines)
        let port: UInt16
        if let embedded = parsed.port {
            if trimmedPort.isEmpty || trimmedPort == String(embedded) {
                portText = String(embedded)
                port = embedded
            } else {
                portText = String(embedded)
                errorMessage = String(
                    localized:
                        "The address contains a different port. The Port field was updated; check it and run again."
                )
                return nil
            }
        } else {
            guard let field = UInt16(trimmedPort), field > 0 else {
                errorMessage = String(localized: "Enter a host and a port between 1 and 65535.")
                return nil
            }
            port = field
        }
        return (parsed.host, port)
    }

    func run() {
        guard !isRunning else { return }
        guard let endpoint = resolveEndpoint() else { return }
        errorMessage = nil
        report = nil
        selectedHistoryID = nil
        isRunning = true
        runID += 1
        let current = runID
        let duration = duration
        let direction = direction
        let runner = self.runner
        AnalysisTarget.shared.remember(
            ToolTarget(host: endpoint.host, port: endpoint.port).display)
        task = Task { [weak self] in
            do {
                let measured = try await runner.run(
                    host: endpoint.host,
                    port: endpoint.port,
                    durationSeconds: duration,
                    direction: direction
                )
                guard let self, !Task.isCancelled, self.runID == current else { return }
                self.report = measured
                self.record(measured)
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
        selectedHistoryID = nil
        errorMessage = nil
    }
}
