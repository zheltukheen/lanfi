import Foundation
import SwiftUI
import LanFiCore

// MARK: - Ping

@MainActor
final class PingToolModel: ObservableObject {
    @Published var host = "1.1.1.1"
    @Published var transport: PingTransport = .icmp
    @Published var count = 10
    @Published var continuous = false
    @Published var interval = 0.5
    @Published var portText = "443"
    @Published private(set) var samples: [PingSample] = []
    @Published private(set) var isRunning = false
    @Published private(set) var runHost: String?
    @Published var errorMessage: String?

    private var task: Task<Void, Never>?
    private var runID = UUID()
    private let makeProbe: @Sendable (PingTransport, UInt16?) -> any PingProbing

    init(
        makeProbe: @escaping @Sendable (PingTransport, UInt16?) -> any PingProbing = {
            transport, port in
            transport == .tcp ? TCPPingProbe(port: port ?? 443) : ICMPPingProbe()
        }
    ) {
        self.makeProbe = makeProbe
    }

    var statistics: PingStatistics? {
        guard let runHost, !samples.isEmpty else { return nil }
        return PingStatistics(host: runHost, samples: samples)
    }

    var port: UInt16? { UInt16(portText) }

    func run() {
        guard !isRunning else { return }
        guard let target = ToolTarget.parse(host, defaultPort: 443) else {
            errorMessage = String(localized: "Enter a host name or address.")
            return
        }
        guard transport == .icmp || (port ?? 0) > 0 else {
            errorMessage = String(localized: "Enter a TCP port between 1 and 65535.")
            return
        }
        AnalysisTarget.shared.remember(target.display)
        errorMessage = nil
        samples = []
        runHost = target.host
        runID = UUID()
        let token = runID
        isRunning = true

        let probe = makeProbe(transport, transport == .tcp ? (port ?? 443) : nil)
        let service = PingService(probe: probe)
        let total = continuous ? 10_000 : count
        let delay = interval
        task = Task { [weak self] in
            guard let self else { return }
            for await sample in service.stream(
                host: target.host, count: total, interval: delay)
            {
                guard !Task.isCancelled, self.runID == token else { break }
                self.samples.append(sample)
            }
            if self.runID == token {
                self.isRunning = false
                self.task = nil
            }
        }
    }

    func stop() {
        // Invalidate first: a late sample or the old task tail must not touch a
        // new run or the finished metrics.
        runID = UUID()
        task?.cancel()
        task = nil
        isRunning = false
    }

    func clear() {
        stop()
        samples = []
        runHost = nil
        errorMessage = nil
    }
}
