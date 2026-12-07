import CoreWLAN
import Foundation
import LanFiCore

/// The link behind a gateway probe, read from CoreWLAN and the system route.
@MainActor
enum GatewayLinkReader {
    static func currentIdentity() -> GatewayLatencyIdentity? {
        guard let interface = CWWiFiClient.shared().interface(),
            let gateway = DefaultGateway.resolve()
        else { return nil }
        return GatewayLatencyIdentity(
            interface: interface.interfaceName ?? "",
            ssid: interface.ssid() ?? "",
            bssid: interface.bssid() ?? "",
            gateway: gateway)
    }
}

/// G21 — samples the gateway's round-trip time for the connected link and
/// compares each reading with a stored reference for the same link.
///
/// Sampling is local (ICMP to the default gateway) and slow: one probe a
/// minute while the app is active. A reading taken across a change of
/// interface, BSSID, SSID or gateway is dropped rather than re-attributed to
/// whichever link the app happens to be on when the probe returns.
@MainActor
final class GatewayLatencyMonitor: ObservableObject {
    static let shared = GatewayLatencyMonitor()
    static let interval: TimeInterval = 60
    static let pulsesPerSample = 3

    @Published private(set) var baseline: GatewayLatencyBaseline
    @Published private(set) var latest: GatewayLatencySample?
    @Published private(set) var verdict: GatewayLatencyVerdict = .noReference(
        needed: GatewayLatencyBaseline.minimumReferenceSamples)
    @Published private(set) var isSampling = false

    private let store: GatewayLatencyStore
    private let clock: any Clock
    private let readIdentity: @MainActor () -> GatewayLatencyIdentity?
    private let probe: @Sendable (String, Int) async -> Double?
    private let poller = RepeatingTimer()
    private var isApplicationActive = true

    init(
        store: GatewayLatencyStore = GatewayLatencyStore(),
        clock: any Clock = SystemClock(),
        readIdentity: @escaping @MainActor () -> GatewayLatencyIdentity? = {
            GatewayLinkReader.currentIdentity()
        },
        probe: @escaping @Sendable (String, Int) async -> Double? = { host, count in
            await NativePing.ping(host: host, count: count, timeoutMilliseconds: 600)?
                .averageMilliseconds
        }
    ) {
        self.store = store
        self.clock = clock
        self.readIdentity = readIdentity
        self.probe = probe
        var loaded = store.load()
        loaded.trim(now: clock.now)
        baseline = loaded
        latest = loaded.latestSample
        verdict = GatewayLatencyAssessor.assess(loaded.latestSample, baseline: loaded, now: clock.now)
    }

    func start() {
        poller.start(interval: effectiveInterval, immediately: true) { [weak self] in
            await self?.sampleNow()
        }
    }

    func stop() {
        poller.stop()
    }

    func setApplicationActive(_ active: Bool) {
        guard active != isApplicationActive else { return }
        isApplicationActive = active
        if poller.isRunning {
            poller.stop()
            poller.start(interval: effectiveInterval, immediately: false) { [weak self] in
                await self?.sampleNow()
            }
        }
    }

    /// Probes the gateway once and, when the link did not change while the
    /// probe ran, appends the reading and recomputes the verdict.
    func sampleNow() async {
        guard !isSampling else { return }
        guard let before = readIdentity(), before.isComparable else { return }
        isSampling = true
        defer { isSampling = false }

        guard let milliseconds = await probe(before.gateway, Self.pulsesPerSample),
            milliseconds > 0
        else { return }
        // A roam, a gateway change or a different interface between the two
        // reads means this number belongs to neither link.
        guard let after = readIdentity(), after.matches(before) else { return }

        let sample = GatewayLatencySample(
            at: clock.now, identity: after, milliseconds: milliseconds)
        var updated = baseline
        updated.record(sample, now: sample.at)
        store.save(updated)
        baseline = updated
        latest = sample
        verdict = GatewayLatencyAssessor.assess(sample, baseline: updated, now: sample.at)
    }

    /// Forgets the history. The next reading starts a new reference.
    func reset() {
        store.clear()
        baseline = GatewayLatencyBaseline()
        latest = nil
        verdict = .noReference(needed: GatewayLatencyBaseline.minimumReferenceSamples)
    }

    private var effectiveInterval: TimeInterval {
        isApplicationActive ? Self.interval : Self.interval * 5
    }
}
