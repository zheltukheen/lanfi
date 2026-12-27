import XCTest
import LanFiCore

final class WhoisGeoIPPresentationTests: XCTestCase {
    private let checked = Date(timeIntervalSince1970: 1_700_000_000)

    private func whois(query: String = "example.com") -> WhoisReport {
        WhoisReport(
            query: query, objectType: "domain", name: "EXAMPLE.COM", handle: "D123",
            registrar: "Example Registrar",
            statuses: ["client transfer prohibited"],
            events: [
                WhoisEvent(
                    action: "registration", date: Date(timeIntervalSince1970: 800_000_000)),
                WhoisEvent(
                    action: "expiration", date: Date(timeIntervalSince1970: 1_800_000_000)),
            ],
            nameservers: ["ns1.example.com", "ns2.example.com"])
    }

    private func geo(query: String = "example.com", ip: String = "203.0.113.1") -> GeoIPReport {
        GeoIPReport(
            query: query, ip: ip, type: "IPv4", continent: "Europe",
            country: "Netherlands", countryCode: "NL", flag: "🇳🇱", region: "North Holland",
            city: "Amsterdam", latitude: 52.374, longitude: 4.889, asn: 64500,
            organization: "Example Network", isp: "Example ISP", timezone: "Europe/Amsterdam",
            utcOffset: "+01:00")
    }

    private func presentation(
        mode: WhoisGeoIPMode = .target,
        target: String = "example.com",
        whoisReport: WhoisReport? = nil,
        geoReport: GeoIPReport? = nil,
        whoisError: String? = nil,
        geoError: String? = nil,
        whoisRunning: Bool = false,
        geoRunning: Bool = false,
        whoisResultTarget: String? = nil,
        geoResultTarget: String? = nil,
        geoResultWasMyIP: Bool = false
    ) -> WhoisGeoIPPresentation {
        WhoisGeoIPPresentation(
            mode: mode, target: target, whoisRunning: whoisRunning, geoRunning: geoRunning,
            whoisReport: whoisReport, geoReport: geoReport, whoisError: whoisError,
            geoError: geoError, whoisResultTarget: whoisResultTarget, geoResultTarget: geoResultTarget,
            geoResultWasMyIP: geoResultWasMyIP, whoisCheckedAt: checked, geoCheckedAt: checked)
    }

    func testBothAnswersAreReadyWithDistinctSubstates() {
        let state = presentation(
            whoisReport: whois(), geoReport: geo(),
            whoisResultTarget: "example.com", geoResultTarget: "example.com")
        XCTAssertEqual(state.outcome, .complete)
        XCTAssertEqual(state.statusText, "EXAMPLE.COM")
        XCTAssertEqual(state.statusTone, .good)
        XCTAssertEqual(state.whoisState, .ready)
        XCTAssertEqual(state.geoState, .ready)
        XCTAssertTrue(state.hasWhoisContent)
        XCTAssertTrue(state.hasGeoContent)
    }

    func testWhoisOnlyIsNamedAsAPartialResult() {
        let state = presentation(
            whoisReport: whois(), whoisResultTarget: "example.com")
        XCTAssertEqual(state.outcome, .partial(whoisReady: true, geoReady: false))
        XCTAssertEqual(
            state.statusText, "Partial result: Whois ready, GeoIP unavailable.")
        XCTAssertEqual(state.statusTone, .warning)
        XCTAssertEqual(state.whoisState, .ready)
        XCTAssertEqual(state.geoState, .idle)
    }

    func testGeoOnlyAndOneFailureAreNamedAsPartialResults() {
        let geoOnly = presentation(
            geoReport: geo(), geoResultTarget: "example.com")
        XCTAssertEqual(geoOnly.outcome, .partial(whoisReady: false, geoReady: true))
        XCTAssertEqual(
            geoOnly.statusText, "Partial result: GeoIP ready, Whois unavailable.")

        let whoisReadyGeoFailed = presentation(
            whoisReport: whois(), geoError: "GeoIP returned HTTP 503.",
            whoisResultTarget: "example.com", geoResultTarget: "example.com")
        XCTAssertEqual(
            whoisReadyGeoFailed.statusText, "Partial result: Whois ready, GeoIP failed.")
        XCTAssertEqual(whoisReadyGeoFailed.statusTone, .warning)
        XCTAssertEqual(whoisReadyGeoFailed.geoState, .failed)

        let geoReadyWhoisFailed = presentation(
            geoReport: geo(), whoisError: "RDAP returned HTTP 500.",
            whoisResultTarget: "example.com", geoResultTarget: "example.com")
        XCTAssertEqual(
            geoReadyWhoisFailed.statusText, "Partial result: GeoIP ready, Whois failed.")
        XCTAssertEqual(geoReadyWhoisFailed.whoisState, .failed)
    }

    func testBothFailuresAreBADNotPartial() {
        let state = presentation(
            whoisError: "RDAP returned HTTP 500.", geoError: "GeoIP returned HTTP 503.",
            whoisResultTarget: "example.com", geoResultTarget: "example.com")
        XCTAssertEqual(state.outcome, .failed)
        XCTAssertEqual(state.statusText, "Failed")
        XCTAssertEqual(state.statusTone, .bad)
        XCTAssertEqual(state.whoisState, .failed)
        XCTAssertEqual(state.geoState, .failed)
    }

    func testMyIPModeHidesWhoisAndDoesNotUseTheTargetField() {
        let state = presentation(
            mode: .myIP, target: "another.example",
            whoisReport: whois(query: "another.example"),
            geoReport: geo(query: "My IP", ip: "198.51.100.7"),
            whoisResultTarget: "another.example", geoResultTarget: nil,
            geoResultWasMyIP: true)
        XCTAssertEqual(state.outcome, .complete)
        XCTAssertEqual(state.statusText, "198.51.100.7")
        XCTAssertNil(state.activeWhoisReport)
        XCTAssertFalse(state.hasWhoisContent)
        XCTAssertEqual(state.activeGeoReport?.ip, "198.51.100.7")
    }

    func testResultFromAnOldTargetIsHiddenUnderTheNewDraft() {
        let state = presentation(
            target: "new.example", whoisReport: whois(query: "example.com"),
            geoReport: geo(query: "example.com"),
            whoisResultTarget: "example.com", geoResultTarget: "example.com")
        XCTAssertEqual(state.outcome, .idle)
        XCTAssertFalse(state.hasContent)
        XCTAssertNil(state.activeWhoisReport)
        XCTAssertNil(state.activeGeoReport)
        XCTAssertEqual(state.statusText, "Ready")
    }

    func testRunningStateUsesTheSavedTarget() {
        let state = presentation(
            whoisRunning: true, geoRunning: true,
            whoisResultTarget: "example.com", geoResultTarget: "example.com")
        XCTAssertEqual(state.outcome, .running)
        XCTAssertEqual(state.statusText, "Looking up…")
        XCTAssertEqual(state.whoisState, .running)
        XCTAssertEqual(state.geoState, .running)
    }

    func testWhoisCopyKeepsLongRegistrantAndEventLinesWithTimestamps() {
        let longRegistrar = String(repeating: "Registrar Legal Name ", count: 8)
        let longAction = String(repeating: "transfer lock applied ", count: 6)
        let report = WhoisReport(
            query: "example.com", objectType: "domain", name: "EXAMPLE.COM", handle: "D123",
            registrar: longRegistrar, statuses: [],
            events: [
                WhoisEvent(action: longAction, date: Date(timeIntervalSince1970: 1_700_000_000)),
                WhoisEvent(action: "registration", date: nil),
            ], nameservers: [])
        let document = WhoisGeoIPCopy.whois(
            report: report, source: "RDAP", checkedAt: checked)

        XCTAssertEqual(document.lineCount, 14)
        XCTAssertTrue(document.text.contains(longRegistrar))
        XCTAssertTrue(document.text.contains(longAction))
        XCTAssertTrue(document.text.contains("Source: RDAP"))
        XCTAssertTrue(document.text.contains("Checked: 2023-11-14T22:13:20Z"))
        XCTAssertTrue(document.text.contains("Statuses: —"))
        XCTAssertTrue(document.text.contains("Nameservers: —"))
        XCTAssertEqual(
            document.text.split(separator: "\n", omittingEmptySubsequences: false).count,
            document.lineCount)
        XCTAssertTrue(WhoisRecordPresentation.isLong(longRegistrar))
        XCTAssertTrue(WhoisRecordPresentation.longLines(for: report).contains(longRegistrar))
    }

    func testEmptyWhoisReportCopyStillHasHeaderAndMissingFields() {
        let report = WhoisReport(
            query: "empty.example", objectType: "", name: "", handle: nil, registrar: nil,
            statuses: [], events: [], nameservers: [])
        let document = WhoisGeoIPCopy.whois(report: report, checkedAt: nil)

        XCTAssertEqual(document.lineCount, 12)
        XCTAssertTrue(document.text.contains("LanFi Whois empty.example"))
        XCTAssertTrue(document.text.contains("Checked: —"))
        XCTAssertTrue(document.text.contains("Registrar: —"))
        XCTAssertTrue(document.text.contains("Events: 0"))
    }

    func testGeoIPCopyCarriesSourceApproximateDataAndCheckedTime() {
        let report = geo()
        let document = WhoisGeoIPCopy.geoIP(
            report: report, source: "ipwho.is", checkedAt: checked)

        XCTAssertEqual(document.lineCount, 13)
        XCTAssertTrue(document.text.contains("LanFi GeoIP example.com"))
        XCTAssertTrue(document.text.contains("Source: ipwho.is"))
        XCTAssertTrue(document.text.contains("Checked: 2023-11-14T22:13:20Z"))
        XCTAssertTrue(document.text.contains("ASN: AS64500"))
        XCTAssertTrue(document.text.contains("Amsterdam"))
    }
}

@MainActor
final class WhoisGeoIPModelMetadataTests: XCTestCase {
    private actor Gate {
        private var continuation: CheckedContinuation<Void, Never>?
        private var opened = false
        func wait() async {
            if opened { return }
            await withCheckedContinuation { continuation = $0 }
        }
        func open() {
            opened = true
            continuation?.resume()
            continuation = nil
        }
    }

    func testWhoisAndGeoIPTimestampAndSourceComeFromTheirOwnRun() async {
        let fixed = Date(timeIntervalSince1970: 1_700_000_000)
        let whois = WhoisToolModel(
            lookup: { query in
                WhoisReport(
                    query: query, objectType: "domain", name: "EXAMPLE.COM", handle: nil,
                    registrar: nil, statuses: [], events: [], nameservers: [])
            }, clock: { fixed })
        whois.query = "example.com"
        whois.run()
        while whois.isRunning { await Task.yield() }
        XCTAssertEqual(whois.checkedAt, fixed)
        XCTAssertEqual(whois.resultTarget, "example.com")
        XCTAssertEqual(whois.resultSource, "RDAP")

        let geo = GeoIPToolModel(
            lookup: { query in
                GeoIPReport(
                    query: query ?? "My IP", ip: "203.0.113.1", type: "IPv4", continent: "",
                    country: "", countryCode: "", flag: "", region: "", city: "", latitude: 0,
                    longitude: 0, asn: nil, organization: "", isp: "", timezone: "", utcOffset: "")
            }, clock: { fixed })
        geo.query = "example.com"
        geo.run()
        while geo.isRunning { await Task.yield() }
        XCTAssertEqual(geo.checkedAt, fixed)
        XCTAssertEqual(geo.resultTarget, "example.com")
        XCTAssertEqual(geo.resultSource, "ipwho.is")
    }

    func testMyIPAliasDiscardsStoredResultWithoutStartingALookup() async {
        let model = GeoIPToolModel { query in
            GeoIPReport(
                query: query ?? "My IP", ip: "198.51.100.7", type: "IPv4", continent: "",
                country: "", countryCode: "", flag: "", region: "", city: "", latitude: 0,
                longitude: 0, asn: nil, organization: "", isp: "", timezone: "", utcOffset: "")
        }
        model.run(myIP: true)
        while model.isRunning { await Task.yield() }
        XCTAssertEqual(model.report?.ip, "198.51.100.7")
        XCTAssertTrue(model.lastWasMyIP)

        model.discardMyIPResultIfNeeded()
        XCTAssertNil(model.report)
        XCTAssertFalse(model.lastWasMyIP)
        XCTAssertFalse(model.isRunning)
    }

    func testAliasDiscardLeavesARegularTargetResultAlone() async {
        let model = GeoIPToolModel { query in
            GeoIPReport(
                query: query ?? "My IP", ip: "203.0.113.1", type: "IPv4", continent: "",
                country: "", countryCode: "", flag: "", region: "", city: "", latitude: 0,
                longitude: 0, asn: nil, organization: "", isp: "", timezone: "", utcOffset: "")
        }
        model.query = "example.com"
        model.run()
        while model.isRunning { await Task.yield() }
        model.discardMyIPResultIfNeeded()
        XCTAssertEqual(model.report?.ip, "203.0.113.1")
    }

    func testEditingTheTargetLeavesMyIPMode() async {
        let model = GeoIPToolModel { query in
            GeoIPReport(
                query: query ?? "My IP", ip: "198.51.100.7", type: "IPv4", continent: "",
                country: "", countryCode: "", flag: "", region: "", city: "", latitude: 0,
                longitude: 0, asn: nil, organization: "", isp: "", timezone: "", utcOffset: "")
        }
        model.run(myIP: true)
        while model.isRunning { await Task.yield() }
        XCTAssertTrue(model.lastWasMyIP)
        model.query = "other.example"
        XCTAssertFalse(model.lastWasMyIP)
        XCTAssertNil(model.report)
    }
}
