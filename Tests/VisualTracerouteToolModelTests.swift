import Combine
import LanFiCore
import XCTest

@MainActor
final class VisualTracerouteToolModelTests: XCTestCase {
    private final class ScriptedStreamingRunner: TracerouteStreaming, @unchecked Sendable {
        private let lock = NSLock()
        private var scripts: [(hops: [TracerouteHop], error: Error?)] = []
        private var probeList: [TracerouteProbe] = []

        func enqueue(_ hops: [TracerouteHop], error: Error? = nil) {
            lock.lock()
            scripts.append((hops, error))
            lock.unlock()
        }

        var probes: [TracerouteProbe] {
            lock.lock()
            defer { lock.unlock() }
            return probeList
        }

        func stream(
            host: String, maxHops: Int, waitSeconds: Int, probes: Int, resolveNames: Bool,
            probe: TracerouteProbe
        ) -> AsyncThrowingStream<TracerouteHop, Error> {
            lock.lock()
            probeList.append(probe)
            let script = scripts.isEmpty ? (hops: [], error: Optional<Error>.none) : scripts.removeFirst()
            lock.unlock()
            return AsyncThrowingStream { continuation in
                for hop in script.hops { continuation.yield(hop) }
                if let error = script.error {
                    continuation.finish(throwing: error)
                } else {
                    continuation.finish()
                }
            }
        }
    }

    private final class PausableRunner: TracerouteStreaming, @unchecked Sendable {
        private let lock = NSLock()
        private var continuation: AsyncThrowingStream<TracerouteHop, Error>.Continuation?
        private var probeList: [TracerouteProbe] = []

        var probes: [TracerouteProbe] {
            lock.lock()
            defer { lock.unlock() }
            return probeList
        }

        func hasContinuation() -> Bool {
            lock.lock()
            defer { lock.unlock() }
            return continuation != nil
        }

        func yield(_ hop: TracerouteHop) {
            lock.lock()
            let current = continuation
            lock.unlock()
            current?.yield(hop)
        }

        func finish(error: Error? = nil) {
            lock.lock()
            let current = continuation
            continuation = nil
            lock.unlock()
            if let error {
                current?.finish(throwing: error)
            } else {
                current?.finish()
            }
        }

        func stream(
            host: String, maxHops: Int, waitSeconds: Int, probes: Int, resolveNames: Bool,
            probe: TracerouteProbe
        ) -> AsyncThrowingStream<TracerouteHop, Error> {
            lock.lock()
            probeList.append(probe)
            lock.unlock()
            return AsyncThrowingStream { continuation in
                lock.lock()
                self.continuation = continuation
                lock.unlock()
            }
        }
    }

    private actor GeoGate {
        private(set) var started = 0
        private let responses: AsyncStream<GeoIPReport>
        private let continuation: AsyncStream<GeoIPReport>.Continuation

        init() {
            (responses, continuation) = AsyncStream.makeStream(bufferingPolicy: .bufferingNewest(1))
        }

        func wait() async throws -> GeoIPReport {
            started += 1
            var iterator = responses.makeAsyncIterator()
            guard let report = await iterator.next() else { throw CancellationError() }
            return report
        }

        func open(_ report: GeoIPReport) {
            continuation.yield(report)
        }
    }

    private actor QueryRecorder {
        private(set) var queries: [String?] = []

        func record(_ query: String?) {
            queries.append(query)
        }
    }

    private func waitUntil(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<600 {
            if condition() { return }
            await Task.yield()
        }
        XCTFail("Condition not reached")
    }

    func testDelayedGeoFromOlderRouteDoesNotPaintNewRoute() async {
        let runner = ScriptedStreamingRunner()
        let gate = GeoGate()
        let older = makeGeo(query: "203.0.113.10", ip: "203.0.113.10", city: "Old City")
        let model = VisualTracerouteToolModel(runner: runner) { query in
            if query == "203.0.113.10" { return try await gate.wait() }
            return makeGeo(query: query, ip: query ?? "198.51.100.1")
        }

        runner.enqueue([makeHop(2, "203.0.113.10")])
        model.host = "first.example"
        model.run()
        while await gate.started == 0 || model.hops.isEmpty { await Task.yield() }
        XCTAssertEqual(model.phase, .enriching)
        XCTAssertEqual(model.tracedHost, "first.example")

        model.stop()
        runner.enqueue([makeHop(2, "203.0.113.20")])
        model.host = "second.example"
        model.run()
        await waitUntil {
            model.phase == .idle && model.hops.first?.geo?.ip == "203.0.113.20"
        }
        XCTAssertEqual(model.tracedHost, "second.example")
        XCTAssertEqual(model.hops.first?.hop.address, "203.0.113.20")
        XCTAssertEqual(model.hops.first?.geo?.city, "City")

        await gate.open(older)
        for _ in 0..<50 { await Task.yield() }
        XCTAssertEqual(model.hops.first?.hop.address, "203.0.113.20")
        XCTAssertEqual(model.hops.first?.geo?.ip, "203.0.113.20")
        XCTAssertNotEqual(model.hops.first?.geo?.city, "Old City")
        XCTAssertEqual(model.tracedHost, "second.example")
    }

    func testGeoIsAppliedByAddressAndOneLookupPerAddress() async {
        let runner = ScriptedStreamingRunner()
        let recorder = QueryRecorder()
        runner.enqueue([
            makeHop(1, "203.0.113.5"),
            makeHop(2, "203.0.113.5"),
            makeHop(3, "10.0.0.1"),
        ])
        let model = VisualTracerouteToolModel(runner: runner) { query in
            await recorder.record(query)
            return makeGeo(query: query, ip: query ?? "198.51.100.1")
        }
        model.run()
        await waitUntil { model.phase == .idle && model.hops.count == 3 }
        XCTAssertEqual(model.mappedCount, 2)
        XCTAssertNil(model.hops.first(where: { $0.id == 3 })?.geo)
        XCTAssertEqual(model.hops.first(where: { $0.id == 1 })?.geo?.ip, "203.0.113.5")
        XCTAssertEqual(model.hops.first(where: { $0.id == 2 })?.geo?.ip, "203.0.113.5")
        let queries = await recorder.queries
        XCTAssertEqual(queries.filter { $0 == "203.0.113.5" }.count, 1)
        XCTAssertFalse(queries.contains("10.0.0.1"))
    }

    func testStreamingProgressAndCurrentHopAreIncremental() async {
        let runner = PausableRunner()
        let model = VisualTracerouteToolModel(runner: runner) { query in
            makeGeo(query: query, ip: query ?? "198.51.100.1")
        }
        model.host = "example.test"
        model.maxHops = 10
        model.run()
        while !runner.hasContinuation() { await Task.yield() }
        XCTAssertEqual(model.phase, .tracing)
        XCTAssertEqual(model.progress, 0, accuracy: 0.001)

        runner.yield(makeHop(4, "10.0.0.1", ms: 12))
        await waitUntil { model.hops.count == 1 }
        XCTAssertEqual(model.progress, 0.4, accuracy: 0.001)
        XCTAssertEqual(model.currentAddress, "10.0.0.1")
        XCTAssertEqual(model.currentMilliseconds ?? 0, 12, accuracy: 0.001)
        XCTAssertEqual(model.currentTTL, 4)

        runner.yield(makeHop(8, "10.0.0.2", ms: 20))
        await waitUntil { model.hops.count == 2 }
        XCTAssertEqual(model.progress, 0.8, accuracy: 0.001)
        XCTAssertEqual(model.currentTTL, 8)

        // A live edit of max hops must not move the denominator of this run.
        model.maxHops = 40
        XCTAssertEqual(model.progress, 0.8, accuracy: 0.001)

        runner.finish()
        await waitUntil { model.phase == .idle }
        XCTAssertEqual(model.progress, 1, accuracy: 0.001)
    }

    func testTimeoutKeepsPartialHops() async {
        let runner = ScriptedStreamingRunner()
        runner.enqueue(
            [makeHop(1, "10.0.0.1"), makeHop(2, "10.0.0.2"), makeHop(3, "10.0.0.3")],
            error: TracerouteError.timedOut)
        let model = VisualTracerouteToolModel(runner: runner) { query in
            makeGeo(query: query, ip: query ?? "198.51.100.1")
        }
        model.run()
        await waitUntil { model.phase == .idle && model.hops.count == 3 }
        XCTAssertEqual(model.hops.map(\.id), [1, 2, 3])
        XCTAssertNotNil(model.errorMessage)
        XCTAssertEqual(model.progress, 1, accuracy: 0.001)
    }

    func testUDPFallbackReplacesSilentICMPHops() async {
        let runner = ScriptedStreamingRunner()
        runner.enqueue([makeHop(1, nil)])
        runner.enqueue([makeHop(1, "203.0.113.9")])
        let model = VisualTracerouteToolModel(runner: runner) { query in
            makeGeo(query: query, ip: query ?? "198.51.100.1")
        }
        model.run()
        await waitUntil {
            model.phase == .idle && model.probe == .udp
                && model.hops.first?.hop.address == "203.0.113.9"
        }
        XCTAssertEqual(runner.probes, [.icmp, .udp])
        XCTAssertEqual(model.hops.count, 1)
    }

    func testCopyTextUsesTracedHostAndTTLOrder() async {
        let runner = ScriptedStreamingRunner()
        runner.enqueue([
            makeHop(2, "203.0.113.2", ms: 20),
            makeHop(1, "10.0.0.1", ms: 5),
        ])
        let model = VisualTracerouteToolModel(runner: runner) { query in
            makeGeo(query: query, ip: query ?? "198.51.100.1")
        }
        model.host = "original.test"
        model.run()
        await waitUntil { model.phase == .idle && model.hops.count == 2 }
        model.host = "other.test"
        let lines = model.copyText.components(separatedBy: "\n")
        XCTAssertEqual(lines.first, "LanFi traceroute original.test")
        XCTAssertTrue(lines[2].hasPrefix("1\t10.0.0.1"))
        XCTAssertTrue(lines[3].hasPrefix("2\t203.0.113.2"))
    }

    func testGeoResponseCanArriveBeforeLookupStarts() async throws {
        let gate = GeoGate()
        let report = makeGeo(query: "203.0.113.10", ip: "203.0.113.10", city: "Resolved")
        await gate.open(report)
        let received = try await gate.wait()
        XCTAssertEqual(received.ip, report.ip)
    }

    func testLastLocatedHopStaysVisibleUntilLookupsFinish() async {
        let runner = ScriptedStreamingRunner()
        let gate = GeoGate()
        let resolved = makeGeo(query: "203.0.113.10", ip: "203.0.113.10", city: "Resolved")
        let model = VisualTracerouteToolModel(runner: runner) { query in
            if query == "203.0.113.10" { return try await gate.wait() }
            return makeGeo(query: query, ip: query ?? "198.51.100.1")
        }
        runner.enqueue([
            makeHop(1, "10.0.0.1", ms: 4),
            makeHop(2, "203.0.113.10", ms: 18),
        ])
        let (phases, continuation) = AsyncStream<VisualTracerouteToolModel.Phase>.makeStream()
        let subscription = model.$phase.sink { continuation.yield($0) }
        defer { subscription.cancel() }
        var iterator = phases.makeAsyncIterator()
        model.run()
        while let phase = await iterator.next(), phase != .enriching {}
        XCTAssertEqual(model.currentAddress, "203.0.113.10")
        XCTAssertNil(model.lastLocatedHop)

        await gate.open(resolved)
        while let phase = await iterator.next(), phase != .idle {}
        XCTAssertEqual(model.lastLocatedHop?.id, 2)
        XCTAssertEqual(model.lastLocatedText, "Resolved, Country · 203.0.113.10")
    }

    func testSelectionAndFitRouteResetOnNewTrace() async {
        let runner = ScriptedStreamingRunner()
        runner.enqueue([makeHop(1, "203.0.113.1"), makeHop(2, "203.0.113.2")])
        let model = VisualTracerouteToolModel(runner: runner) { query in
            makeGeo(query: query, ip: query ?? "198.51.100.1")
        }
        model.run()
        await waitUntil { model.phase == .idle && model.hops.count == 2 }

        model.selectHop(2)
        XCTAssertEqual(model.selectedTTL, 2)
        XCTAssertEqual(model.fitRequest, 0)

        model.fitRoute()
        XCTAssertNil(model.selectedTTL)
        XCTAssertEqual(model.fitRequest, 1)

        model.selectHop(1)
        runner.enqueue([makeHop(1, "203.0.113.3")])
        model.run()
        XCTAssertNil(model.selectedTTL)
        XCTAssertEqual(model.fitRequest, 1)
        await waitUntil { model.phase == .idle && model.hops.count == 1 }

        model.clear()
        XCTAssertNil(model.selectedTTL)
        XCTAssertEqual(model.fitRequest, 1)
    }

    func testPublicFilterHandlesIPv6AndPrivateRanges() {
        XCTAssertTrue(VisualTracerouteFilter.isPublic("1.1.1.1"))
        XCTAssertTrue(VisualTracerouteFilter.isPublic("2001:4860:4860::8888"))
        XCTAssertFalse(VisualTracerouteFilter.isPublic("10.0.0.1"))
        XCTAssertFalse(VisualTracerouteFilter.isPublic("192.168.1.1"))
        XCTAssertFalse(VisualTracerouteFilter.isPublic("fe80::1"))
        XCTAssertFalse(VisualTracerouteFilter.isPublic("fd12:3456::1"))
        XCTAssertFalse(VisualTracerouteFilter.isPublic("::1"))
        XCTAssertFalse(VisualTracerouteFilter.isPublic("ff02::1"))
        XCTAssertFalse(VisualTracerouteFilter.isPublic("::ffff:10.0.0.1"))
        XCTAssertTrue(VisualTracerouteFilter.isPublic("::ffff:1.1.1.1"))
        XCTAssertFalse(VisualTracerouteFilter.isPublic("not-an-address"))
    }
}

private func makeGeo(query: String?, ip: String, city: String = "City") -> GeoIPReport {
    GeoIPReport(
        query: query ?? "My IP", ip: ip, type: "IPv4", continent: "", country: "Country",
        countryCode: "CC", flag: "", region: "", city: city, latitude: 1, longitude: 2,
        asn: nil, organization: "", isp: "", timezone: "", utcOffset: "")
}

private func makeHop(_ ttl: Int, _ address: String?, ms: Double? = 10) -> TracerouteHop {
    TracerouteHop(
        ttl: ttl, address: address, milliseconds: ms.map { [$0] } ?? [],
        timedOut: address == nil)
}
