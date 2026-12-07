import Foundation
import XCTest

final class GatewayLatencyBaselineTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)
    private let link = GatewayLatencyIdentity(
        interface: "en0", ssid: "Lab", bssid: "AA:BB:CC:DD:EE:FF", gateway: "192.168.1.1")

    private func sample(
        _ milliseconds: Double, minutesBefore: Double, identity: GatewayLatencyIdentity? = nil
    ) -> GatewayLatencySample {
        GatewayLatencySample(
            at: now.addingTimeInterval(-minutesBefore * 60),
            identity: identity ?? link, milliseconds: milliseconds)
    }

    /// Twelve readings at `milliseconds`, one minute apart, ending just before now.
    private func quietBaseline(_ milliseconds: Double = 10) -> GatewayLatencyBaseline {
        var baseline = GatewayLatencyBaseline()
        for index in 0..<GatewayLatencyBaseline.minimumReferenceSamples {
            baseline.samples.append(sample(milliseconds, minutesBefore: Double(index + 1)))
        }
        return baseline
    }

    func testNoReferenceBelowTheMinimumSampleCount() {
        var baseline = GatewayLatencyBaseline()
        for index in 0..<(GatewayLatencyBaseline.minimumReferenceSamples - 1) {
            baseline.samples.append(sample(10, minutesBefore: Double(index + 1)))
        }
        XCTAssertNil(baseline.reference(for: link, now: now))
        XCTAssertEqual(
            GatewayLatencyAssessor.assess(sample(10, minutesBefore: 0), baseline: baseline, now: now),
            .noReference(needed: GatewayLatencyBaseline.minimumReferenceSamples))
    }

    func testReferenceIsTheMedianAndMedianAbsoluteDeviation() {
        var baseline = quietBaseline(10)
        baseline.samples[0] = sample(40, minutesBefore: 1)
        let reference = baseline.reference(for: link, now: now)
        XCTAssertEqual(reference?.median, 10)
        // One 40 ms reading among eleven 10 ms readings leaves the median
        // deviation at zero: a single spike cannot widen the band.
        XCTAssertEqual(reference?.mad, 0)
        XCTAssertEqual(reference?.sampleCount, 12)
        XCTAssertEqual(reference?.lowerBound, 9)
        XCTAssertEqual(reference?.upperBound, 11)
    }

    func testReadingInsideTheReferenceIsWithinAndOutsideIsAnOutlier() {
        let baseline = quietBaseline(10)
        XCTAssertEqual(
            GatewayLatencyAssessor.assess(sample(10.5, minutesBefore: 0), baseline: baseline, now: now),
            .within(baseline.reference(for: link, now: now)!))
        XCTAssertEqual(
            GatewayLatencyAssessor.assess(sample(80, minutesBefore: 0), baseline: baseline, now: now),
            .outside(baseline.reference(for: link, now: now)!))
    }

    func testTheJudgedReadingDoesNotWidenItsOwnReference() {
        // Eleven quiet readings plus one outlier being judged: if the outlier
        // were part of the reference it would still be outside, but the
        // reference itself must stay the quiet one.
        var baseline = quietBaseline(10)
        let outlier = sample(90, minutesBefore: 0)
        baseline.samples.append(outlier)
        let reference = baseline.reference(for: link, now: now, excluding: outlier.id)
        XCTAssertEqual(reference?.sampleCount, 12)
        XCTAssertEqual(
            GatewayLatencyAssessor.assess(outlier, baseline: baseline, now: now),
            .outside(reference!))
    }

    func testReferenceDiffersPerLinkAndIsNotShared() {
        let baseline = quietBaseline(10)
        let other = GatewayLatencyIdentity(
            interface: "en0", ssid: "Guest", bssid: "11:22:33:44:55:66", gateway: "10.0.0.1")
        XCTAssertNil(baseline.reference(for: other, now: now))
        XCTAssertEqual(
            GatewayLatencyAssessor.assess(sample(10, minutesBefore: 0, identity: other), baseline: baseline, now: now),
            .noReference(needed: GatewayLatencyBaseline.minimumReferenceSamples))
    }

    func testAnOldReferenceIsStaleInsteadOfCompared() {
        var baseline = GatewayLatencyBaseline()
        for index in 0..<12 {
            baseline.samples.append(sample(10, minutesBefore: Double(index) + 48 * 60))
        }
        let reference = baseline.reference(for: link, now: now)
        XCTAssertNotNil(reference)
        XCTAssertEqual(
            GatewayLatencyAssessor.assess(sample(10, minutesBefore: 0), baseline: baseline, now: now),
            .stale(reference!))
    }

    func testTrimDropsSamplesOutsideRetention() {
        var baseline = GatewayLatencyBaseline()
        baseline.samples = [
            sample(10, minutesBefore: 40 * 24 * 60),
            sample(12, minutesBefore: 10),
        ]
        baseline.trim(now: now)
        XCTAssertEqual(baseline.samples.count, 1)
        XCTAssertEqual(baseline.samples.first?.milliseconds, 12)
    }

    func testNumberOfSamplesIsBounded() {
        var baseline = GatewayLatencyBaseline()
        for index in 0..<(GatewayLatencyBaseline.maximumSamples + 50) {
            baseline.record(sample(Double(index), minutesBefore: Double(index)), now: now)
        }
        XCTAssertEqual(baseline.samples.count, GatewayLatencyBaseline.maximumSamples)
        // The newest readings survive, sorted by time: index 0 is the newest
        // sample, so the oldest kept one is index 599.
        XCTAssertEqual(baseline.samples.first?.milliseconds, 599)
        XCTAssertEqual(baseline.samples.last?.milliseconds, 0)
    }

    func testIdentityMatchRequiresInterfaceNetworkAndGateway() {
        XCTAssertTrue(link.matches(link))
        XCTAssertFalse(
            link.matches(
                GatewayLatencyIdentity(interface: "en1", ssid: link.ssid, bssid: link.bssid, gateway: link.gateway)))
        XCTAssertFalse(
            link.matches(
                GatewayLatencyIdentity(
                    interface: link.interface, ssid: link.ssid, bssid: "00:00:00:00:00:00", gateway: link.gateway)))
        XCTAssertFalse(
            link.matches(
                GatewayLatencyIdentity(
                    interface: link.interface, ssid: link.ssid, bssid: link.bssid, gateway: "192.168.1.254")))
    }

    func testIncompleteIdentityIsNotComparable() {
        XCTAssertFalse(
            GatewayLatencyIdentity(interface: "", ssid: "Lab", bssid: "AA", gateway: "1.1.1.1")
                .isComparable)
        XCTAssertFalse(
            GatewayLatencyIdentity(interface: "en0", ssid: "Lab", bssid: "", gateway: "1.1.1.1")
                .isComparable)
        XCTAssertFalse(
            GatewayLatencyIdentity(interface: "en0", ssid: "Lab", bssid: "AA", gateway: "")
                .isComparable)
        XCTAssertTrue(link.isComparable)
    }
}

@MainActor
final class GatewayLatencyMonitorTests: XCTestCase {
    private let link = GatewayLatencyIdentity(
        interface: "en0", ssid: "Lab", bssid: "AA:BB:CC:DD:EE:FF", gateway: "192.168.1.1")
    private var directory: URL!

    override func setUpWithError() throws {
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LanFiGatewayLatency-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: directory)
    }

    private func makeMonitor(
        identities: [GatewayLatencyIdentity?], rtt: Double? = 24,
        store: GatewayLatencyStore? = nil
    ) -> GatewayLatencyMonitor {
        var remaining = identities
        return GatewayLatencyMonitor(
            store: store ?? GatewayLatencyStore(directory: directory),
            readIdentity: { remaining.isEmpty ? nil : remaining.removeFirst() },
            probe: { _, _ in rtt })
    }

    func testSampleAcrossANetworkChangeIsDropped() async {
        let other = GatewayLatencyIdentity(
            interface: "en0", ssid: "Lab", bssid: "11:22:33:44:55:66", gateway: link.gateway)
        let store = GatewayLatencyStore(directory: directory)
        let monitor = makeMonitor(identities: [link, other], store: store)
        await monitor.sampleNow()
        XCTAssertNil(monitor.latest)
        XCTAssertTrue(monitor.baseline.samples.isEmpty)
        XCTAssertTrue(store.load().samples.isEmpty)
    }

    func testSampleOnAStableLinkIsStoredAndPersisted() async {
        let store = GatewayLatencyStore(directory: directory)
        let monitor = makeMonitor(identities: [link, link], store: store)
        await monitor.sampleNow()
        XCTAssertEqual(monitor.latest?.milliseconds, 24)
        XCTAssertEqual(monitor.latest?.bssid, link.bssid)
        XCTAssertEqual(store.load().samples.count, 1)
    }

    func testAFailedProbeStoresNothing() async {
        let monitor = makeMonitor(identities: [link, link], rtt: nil)
        await monitor.sampleNow()
        XCTAssertNil(monitor.latest)
        XCTAssertTrue(monitor.baseline.samples.isEmpty)
    }

    func testMissingIdentitySkipsTheProbe() async {
        let monitor = makeMonitor(identities: [nil])
        await monitor.sampleNow()
        XCTAssertNil(monitor.latest)
    }

    func testResetForgetsTheStoredHistory() async {
        let store = GatewayLatencyStore(directory: directory)
        let monitor = makeMonitor(identities: [link, link], store: store)
        await monitor.sampleNow()
        monitor.reset()
        XCTAssertNil(monitor.latest)
        XCTAssertTrue(monitor.baseline.samples.isEmpty)
        XCTAssertTrue(store.load().samples.isEmpty)
        XCTAssertEqual(
            monitor.verdict,
            .noReference(needed: GatewayLatencyBaseline.minimumReferenceSamples))
    }
}
