import Foundation
import SwiftUI
import LanFiCore

// MARK: - DNS propagation

@MainActor
final class DNSPropagationToolModel: ObservableObject {
    @Published var host = "example.com"
    @Published var type: DNSRecordType = .a
    @Published var expected = ""
    @Published private(set) var results: [DNSPropagationResult] = []
    @Published private(set) var isRunning = false
    @Published private(set) var progress = DNSPropagationProgress(completed: 0, total: 0)
    @Published var errorMessage: String?

    private var task: Task<Void, Never>?
    private var runID = 0

    /// The resolvers the run asks. Six public resolvers by default.
    var resolvers: [DNSResolver] = DNSResolver.propagation

    /// Test seam: real UDP lookups by default.
    var lookupRunner: @Sendable (String, DNSRecordType, DNSResolver) async throws -> DNSLookupResult = {
        host, type, resolver in
        try await UDPDNSClient().lookup(
            host: host, type: type, resolver: resolver, timeout: 4)
    }

    var summary: DNSPropagationSummary {
        DNSPropagationSummary(expected: expected, results: results)
    }

    func run() {
        guard !isRunning else { return }
        guard let target = ToolTarget.parse(host) else {
            errorMessage = String(localized: "Enter a domain name, for example example.com.")
            return
        }
        let selectedResolvers = resolvers
        guard !selectedResolvers.isEmpty else {
            errorMessage = String(localized: "No resolvers are configured for the propagation check.")
            return
        }
        AnalysisTarget.shared.remember(target.display)
        errorMessage = nil
        results = []
        progress = DNSPropagationProgress(completed: 0, total: selectedResolvers.count)
        isRunning = true
        let selectedType = type
        let lookupRunner = self.lookupRunner
        runID += 1
        let current = runID
        task = Task { [weak self] in
            guard let self else { return }
            let collected = await withTaskGroup(of: DNSPropagationResult.self) { group in
                for resolver in selectedResolvers {
                    group.addTask {
                        do {
                            let lookup = try await lookupRunner(target.host, selectedType, resolver)
                            return DNSPropagationResult(
                                resolver: resolver,
                                records: lookup.records,
                                milliseconds: lookup.milliseconds,
                                error: nil
                            )
                        } catch {
                            return DNSPropagationResult(
                                resolver: resolver,
                                records: [],
                                milliseconds: 0,
                                error: error.localizedDescription
                            )
                        }
                    }
                }
                var values: [DNSPropagationResult] = []
                for await result in group {
                    values.append(result)
                    guard !Task.isCancelled, self.runID == current else { return values }
                    self.results = Self.ordered(values, by: selectedResolvers)
                    self.progress = DNSPropagationProgress(
                        completed: values.count, total: selectedResolvers.count)
                }
                return values
            }
            guard !Task.isCancelled, self.runID == current else { return }
            self.results = Self.ordered(collected, by: selectedResolvers)
            self.progress = DNSPropagationProgress(
                completed: collected.count, total: selectedResolvers.count)
            guard self.runID == current else { return }
            self.isRunning = false
            self.task = nil
        }
    }

    private static func ordered(
        _ values: [DNSPropagationResult], by resolvers: [DNSResolver]
    ) -> [DNSPropagationResult] {
        let order = Dictionary(
            uniqueKeysWithValues: resolvers.enumerated().map { ($1.id, $0) })
        return values.sorted {
            order[$0.resolver.id, default: 99] < order[$1.resolver.id, default: 99]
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
        results = []
        progress = DNSPropagationProgress(completed: 0, total: 0)
        errorMessage = nil
    }
}
