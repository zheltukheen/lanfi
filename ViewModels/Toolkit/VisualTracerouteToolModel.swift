import Foundation
import SwiftUI
import LanFiCore

// MARK: - Visual traceroute

@MainActor
final class VisualTracerouteToolModel: ObservableObject {
    enum Phase: Equatable {
        case idle, tracing, retrying, enriching
    }

    @Published var host = "example.com"
    @Published var maxHops = 20
    /// The classic screen's controls, kept so the merged view can do everything
    /// Traceroute could: probe count, per-probe timeout and PTR names.
    @Published var probes = 1
    @Published var waitSeconds = 2
    @Published var resolveNames = true
    @Published private(set) var hops: [VisualTracerouteHop] = []
    @Published private(set) var phase: Phase = .idle
    @Published private(set) var origin: GeoIPReport?
    @Published private(set) var destination: GeoIPReport?
    @Published private(set) var currentAddress: String?
    @Published private(set) var currentMilliseconds: Double?
    @Published private(set) var probe: TracerouteProbe = .icmp
    @Published private(set) var startedAt: Date?
    @Published private(set) var tracedHost: String?
    /// Hop selected in the map, list or table. One value drives all three, so
    /// selecting a row highlights its pin and selecting a pin highlights its row.
    @Published var selectedTTL: Int?
    /// Bumped only by an explicit Fit Route press. The map does not re-frame on
    /// every hop update, so a zoom the user chose stays where it is.
    @Published private(set) var fitRequest = 0
    @Published var errorMessage: String?

    private let runner: any TracerouteStreaming
    private let geoLookup: @Sendable (String?) async throws -> GeoIPReport

    private var task: Task<Void, Never>?
    private var lookupTasks: [String: Task<Void, Never>] = [:]
    private var originTask: Task<Void, Never>?
    private var destinationTask: Task<Void, Never>?
    private var geoCache: [String: GeoIPReport] = [:]
    private var activeLimit = 20
    /// Bumped on start, stop and clear so a late stream element or geo answer
    /// from an earlier route cannot paint the current route.
    private var generation = 0
    private var pendingLookups = 0

    init(
        runner: any TracerouteStreaming = SystemTracerouteRunner(),
        geoLookup: @escaping @Sendable (String?) async throws -> GeoIPReport = {
            try await GeoIPClient().lookup($0)
        }
    ) {
        self.runner = runner
        self.geoLookup = geoLookup
    }

    var isRunning: Bool { phase != .idle }
    var routeHost: String { tracedHost ?? host }
    var mappedCount: Int { hops.filter { $0.geo != nil }.count }

    /// Last hop that already has a location. Kept visible while the remaining
    /// lookups finish so the map and the status card never go blank.
    var lastLocatedHop: VisualTracerouteHop? {
        hops.sorted { $0.id < $1.id }.last(where: { $0.geo != nil })
    }

    var lastLocatedText: String? {
        guard let hop = lastLocatedHop, let geo = hop.geo else { return nil }
        let location = [geo.city, geo.country].filter { !$0.isEmpty }.joined(
            separator: ", ")
        let address = hop.hop.address ?? "*"
        return location.isEmpty ? address : "\(location) · \(address)"
    }

    func selectHop(_ ttl: Int?) {
        guard selectedTTL != ttl else { return }
        selectedTTL = ttl
    }

    func fitRoute() {
        selectedTTL = nil
        fitRequest += 1
    }

    var progress: Double {
        if phase == .idle {
            return hops.isEmpty ? 0 : 1
        }
        guard activeLimit > 0 else { return 0 }
        let reached = Double(hops.map(\.id).max() ?? 0)
        return min(1, reached / Double(activeLimit))
    }

    var currentTTL: Int? {
        guard isRunning else { return nil }
        return hops.last?.id
    }

    func run() {
        guard phase != .tracing, phase != .retrying else { return }
        guard let target = ToolTarget.parse(host) else {
            errorMessage = String(localized: "Enter a host name or address.")
            return
        }
        AnalysisTarget.shared.remember(target.display)
        generation &+= 1
        let current = generation
        cancelLookups()

        errorMessage = nil
        hops = []
        origin = nil
        destination = nil
        currentAddress = nil
        currentMilliseconds = nil
        selectedTTL = nil
        startedAt = Date()
        tracedHost = target.host
        probe = .icmp
        phase = .tracing
        let limit = max(1, maxHops)
        activeLimit = limit
        let wait = waitSeconds
        let probeCount = probes
        let names = resolveNames
        let targetHost = target.host
        let runner = self.runner

        locateOrigin(generation: current)
        locateDestination(host: targetHost, generation: current)

        task = Task { [weak self] in
            guard let self else { return }
            do {
                let sawAddress = try await self.consumeStream(
                    runner: runner, host: targetHost, maxHops: limit, waitSeconds: wait,
                    probes: probeCount, resolveNames: names, probe: .icmp, generation: current)
                if !sawAddress, self.generation == current, !Task.isCancelled {
                    self.phase = .retrying
                    self.probe = .udp
                    self.hops = []
                    self.currentAddress = nil
                    self.currentMilliseconds = nil
                    _ = try await self.consumeStream(
                        runner: runner, host: targetHost, maxHops: limit, waitSeconds: wait,
                        probes: probeCount, resolveNames: names, probe: .udp, generation: current)
                }
                guard self.generation == current else { return }
                self.finishTrace(generation: current)
            } catch is CancellationError {
                guard self.generation == current else { return }
                self.finishTrace(generation: current)
            } catch {
                guard self.generation == current else { return }
                self.errorMessage = error.localizedDescription
                self.finishTrace(generation: current)
            }
        }
    }

    private func consumeStream(
        runner: any TracerouteStreaming,
        host: String,
        maxHops: Int,
        waitSeconds: Int,
        probes: Int,
        resolveNames: Bool,
        probe: TracerouteProbe,
        generation current: Int
    ) async throws -> Bool {
        var sawAddress = false
        for try await hop in runner.stream(
            host: host, maxHops: maxHops, waitSeconds: waitSeconds, probes: probes,
            resolveNames: resolveNames, probe: probe)
        {
            guard !Task.isCancelled, self.generation == current else { return sawAddress }
            upsert(hop)
            currentAddress = hop.address
            currentMilliseconds = hop.averageMilliseconds
            if let address = hop.address {
                sawAddress = true
                if VisualTracerouteFilter.isPublic(address) {
                    locate(address: address, generation: current)
                }
            }
        }
        return sawAddress
    }

    private func upsert(_ hop: TracerouteHop) {
        if let index = hops.firstIndex(where: { $0.id == hop.ttl }) {
            let existing = hops[index]
            let geo = existing.hop.address == hop.address ? existing.geo : nil
            hops[index] = VisualTracerouteHop(hop: hop, geo: geo)
        } else {
            hops.append(VisualTracerouteHop(hop: hop, geo: nil))
            hops.sort { $0.id < $1.id }
        }
    }

    private func finishTrace(generation current: Int) {
        guard self.generation == current else { return }
        task = nil
        phase = pendingLookups == 0 ? .idle : .enriching
        // While locations are still resolving, keep the last replied address and
        // latency on the status card instead of showing an empty "waiting" line.
        if phase == .idle {
            currentAddress = nil
            currentMilliseconds = nil
        }
    }

    private func locateOrigin(generation current: Int) {
        pendingLookups += 1
        let lookup = geoLookup
        originTask = Task { [weak self] in
            defer {
                self?.originTask = nil
                self?.lookupFinished(generation: current)
            }
            guard let report = try? await lookup(nil), !Task.isCancelled else { return }
            guard let self, self.generation == current else { return }
            self.origin = report
        }
    }

    private func locateDestination(host: String, generation current: Int) {
        pendingLookups += 1
        let lookup = geoLookup
        destinationTask = Task { [weak self] in
            defer {
                self?.destinationTask = nil
                self?.lookupFinished(generation: current)
            }
            guard let report = try? await lookup(host), !Task.isCancelled else { return }
            guard let self, self.generation == current else { return }
            self.destination = report
        }
    }

    private func locate(address: String, generation current: Int) {
        if let cached = geoCache[address] {
            apply(cached, address: address, generation: current)
            return
        }
        guard lookupTasks[address] == nil else { return }
        pendingLookups += 1
        let lookup = geoLookup
        lookupTasks[address] = Task { [weak self] in
            defer { self?.hopLookupFinished(address: address, generation: current) }
            var report = try? await lookup(address)
            if report == nil {
                guard !Task.isCancelled else { return }
                try? await Task.sleep(nanoseconds: 700_000_000)
                guard !Task.isCancelled else { return }
                report = try? await lookup(address)
            }
            guard let report, !Task.isCancelled, let self, self.generation == current else { return }
            self.geoCache[address] = report
            self.apply(report, address: address, generation: current)
        }
    }

    private func apply(_ report: GeoIPReport, address: String, generation current: Int) {
        guard self.generation == current else { return }
        for index in hops.indices where hops[index].hop.address == address {
            hops[index] = VisualTracerouteHop(hop: hops[index].hop, geo: report)
        }
    }

    private func hopLookupFinished(address: String, generation current: Int) {
        if self.generation == current {
            lookupTasks[address] = nil
        }
        lookupFinished(generation: current)
    }

    private func lookupFinished(generation current: Int) {
        guard self.generation == current else { return }
        pendingLookups = max(0, pendingLookups - 1)
        if phase == .enriching, pendingLookups == 0 {
            phase = .idle
            currentAddress = nil
            currentMilliseconds = nil
        }
    }

    private func cancelLookups() {
        originTask?.cancel()
        destinationTask?.cancel()
        originTask = nil
        destinationTask = nil
        for task in lookupTasks.values { task.cancel() }
        lookupTasks = [:]
        pendingLookups = 0
    }

    func stop() {
        generation &+= 1
        task?.cancel()
        task = nil
        cancelLookups()
        phase = .idle
        currentAddress = nil
        currentMilliseconds = nil
    }

    /// Plain-text route, identical in shape to the Traceroute screen's copy.
    var copyText: String {
        var lines = ["LanFi traceroute \(routeHost)", ""]
        for hop in hops.sorted(by: { $0.id < $1.id }) {
            let location = [hop.geo?.city, hop.geo?.country]
                .compactMap { $0 }
                .filter { !$0.isEmpty }
                .joined(separator: ", ")
            let latency = hop.hop.averageMilliseconds.map { String(format: "%.1f ms", $0) } ?? ""
            lines.append(
                "\(hop.id)\t\(hop.hop.address ?? "*")\t\(hop.hop.hostname ?? "")\t\(latency)\t\(location)"
            )
        }
        return lines.joined(separator: "\n")
    }

    func clear() {
        stop()
        hops = []
        origin = nil
        destination = nil
        startedAt = nil
        tracedHost = nil
        selectedTTL = nil
        probe = .icmp
        geoCache = [:]
        errorMessage = nil
    }
}
