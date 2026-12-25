import LanFiCore
import XCTest

@MainActor
final class AnalysisTargetTests: XCTestCase {
    func testRememberNormalizesAndRejectsInvalidInput() {
        let suite = "AnalysisTargetTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let target = AnalysisTarget(defaults: defaults)

        target.remember("  HTTPS://Example.COM:443/path  ")
        XCTAssertEqual(target.history, ["example.com:443"])
        XCTAssertEqual(target.value, "example.com:443")

        target.remember("not a host")
        target.remember("host:0")
        target.remember("host:65536")
        XCTAssertEqual(target.history, ["example.com:443"])

        target.remember("[2001:db8::1]:5201")
        target.remember("HTTPS://example.com:443/other")
        XCTAssertEqual(target.history, ["example.com:443", "[2001:db8::1]:5201"])
    }

    func testRememberPersistsAndCapsHistory() {
        let suite = "AnalysisTargetTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let target = AnalysisTarget(defaults: defaults)

        for host in ["a.test", "b.test", "c.test", "d.test", "e.test", "f.test"] {
            target.remember(host)
        }
        XCTAssertEqual(target.history, ["f.test", "e.test", "d.test", "c.test", "b.test"])
        let reloaded = AnalysisTarget(defaults: defaults)
        XCTAssertEqual(reloaded.history, target.history)
    }

    func testDraftDoesNotEnterHistory() {
        let suite = "AnalysisTargetTests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { defaults.removePersistentDomain(forName: suite) }
        let target = AnalysisTarget(defaults: defaults)

        target.adopt("half-typed.test")
        XCTAssertTrue(target.history.isEmpty)
        XCTAssertEqual(AnalysisTarget(defaults: defaults).value, "half-typed.test")
    }

    func testInvalidRunTargetDoesNotEnterHistory() async throws {
        try await AnalysisTargetTestSupport.withPreserved {
            let model = VisualTracerouteToolModel(
                runner: EmptyStreamingRunner(),
                geoLookup: { query in makeUnusedGeo(query: query) })
            model.host = "bad host"
            model.run()
            XCTAssertNotNil(model.errorMessage)
            XCTAssertFalse(model.isRunning)
            XCTAssertTrue(AnalysisTarget.shared.history.isEmpty)
        }
    }
}

private struct EmptyStreamingRunner: TracerouteStreaming {
    func stream(
        host: String, maxHops: Int, waitSeconds: Int, probes: Int, resolveNames: Bool,
        probe: TracerouteProbe
    ) -> AsyncThrowingStream<TracerouteHop, Error> {
        AsyncThrowingStream { $0.finish() }
    }
}

private func makeUnusedGeo(query: String?) -> GeoIPReport {
    GeoIPReport(
        query: query ?? "My IP", ip: "198.51.100.1", type: "IPv4", continent: "", country: "",
        countryCode: "", flag: "", region: "", city: "", latitude: 0, longitude: 0, asn: nil,
        organization: "", isp: "", timezone: "", utcOffset: "")
}
