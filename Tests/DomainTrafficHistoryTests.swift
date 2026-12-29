import XCTest

final class DomainTrafficHistoryTests: XCTestCase {
    private var calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC")!
        return calendar
    }()

    private func date(_ value: String) -> Date {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.date(from: value)!
    }

    private func entry(
        host: String, started: Date?, transferSize: Int, postBytes: Int? = nil
    ) -> HAREntry {
        let post =
            postBytes.map {
                HARPostData(
                    mimeType: "application/json", text: String(repeating: "a", count: $0),
                    params: [])
            }
        return HAREntry(
            id: UUID().uuidString,
            started: started,
            duration: 1,
            serverIP: nil,
            connection: nil,
            request: HARRequest(
                method: "POST", url: "https://\(host)/path?secret=1", httpVersion: "HTTP/2",
                headers: [], query: [], cookies: [], postData: post),
            response: HARResponse(
                status: 200, statusText: "OK", httpVersion: "HTTP/2", headers: [],
                content: HARContent(size: 0, compression: nil, mimeType: "text/html", text: nil, encoding: nil),
                redirectURL: nil, transferSize: transferSize),
            timings: .empty,
            isFromCache: false,
            hasRecordedTiming: true)
    }

    private func traffic(_ entries: [HAREntry]) -> HARTraffic {
        HARTraffic(version: "1.2", creator: nil, entries: entries)
    }

    func testRecordsHourlyBucketsPerDomain() {
        var history = DomainTrafficHistory.empty
        let recorded = history.record(
            traffic([
                entry(host: "WWW.Example.COM", started: date("2026-11-19 10:05"), transferSize: 100),
                entry(host: "www.example.com:443", started: date("2026-11-19 10:55"), transferSize: 50),
                entry(host: "cdn.example.com", started: date("2026-11-19 11:05"), transferSize: 7),
            ]), at: date("2026-11-19 12:00"), calendar: calendar)

        XCTAssertTrue(recorded)
        XCTAssertEqual(
            history.domains["www.example.com"]?["2026-11-19T10"], TrafficVolume(received: 150))
        XCTAssertEqual(
            history.volume(forDomain: "cdn.example.com", on: date("2026-11-19 20:00"), calendar: calendar)
                .received, 7)
        XCTAssertEqual(
            history.dayTotal(on: date("2026-11-19 20:00"), calendar: calendar).received, 157)
    }

    func testCountsUploadedBytesAndSkipsUnknownOrEmptyTraffic() {
        var history = DomainTrafficHistory.empty
        history.record(
            traffic([
                entry(
                    host: "api.example.com", started: date("2026-11-19 10:00"), transferSize: 0,
                    postBytes: 12),
                // A cache hit transferred nothing, and an IP literal is not a
                // domain; both are skipped instead of recorded as zero.
                entry(host: "api.example.com", started: date("2026-11-19 10:01"), transferSize: 0),
                entry(host: "93.184.216.34", started: date("2026-11-19 10:02"), transferSize: 40),
            ]), at: date("2026-11-19 10:30"), calendar: calendar)

        XCTAssertEqual(history.domains["api.example.com"]?["2026-11-19T10"]?.sent, 12)
        XCTAssertEqual(history.domains.count, 1)
        XCTAssertFalse(
            history.record(traffic([]), at: date("2026-11-19 10:00"), calendar: calendar))
    }

    func testTopDomainsOrderByTotalAndHideOtherDays() {
        var history = DomainTrafficHistory.empty
        history.record(
            traffic([
                entry(host: "small.example.com", started: date("2026-11-19 09:00"), transferSize: 10),
                entry(host: "big.example.com", started: date("2026-11-19 09:10"), transferSize: 900),
            ]), at: date("2026-11-19 09:30"), calendar: calendar)
        history.record(
            traffic([entry(host: "big.example.com", started: date("2026-11-18 09:00"), transferSize: 9_000)]),
            at: date("2026-11-18 09:30"), calendar: calendar)

        let top = history.topDomains(on: date("2026-11-19 20:00"), calendar: calendar)
        XCTAssertEqual(top.map(\.domain), ["big.example.com", "small.example.com"])
        XCTAssertEqual(top.first?.volume.total, 900)
    }

    func testPruneDropsOldDaysAndEmptyDomains() {
        var history = DomainTrafficHistory.empty
        history.record(
            traffic([entry(host: "old.example.com", started: date("2026-10-01 10:00"), transferSize: 5)]),
            at: date("2026-10-01 10:00"), calendar: calendar)
        history.record(
            traffic([entry(host: "new.example.com", started: date("2026-11-19 10:00"), transferSize: 7)]),
            at: date("2026-11-19 10:00"), calendar: calendar)
        history.prune(now: date("2026-11-19 12:00"), keepDays: 7, calendar: calendar)

        XCTAssertNil(history.domains["old.example.com"])
        XCTAssertEqual(history.domains["new.example.com"]?.count, 1)
    }

    func testCsvEscapesDomainAndRoundTripsThroughCodable() throws {
        var history = DomainTrafficHistory.empty
        history.record(
            traffic([entry(host: "a.example.com", started: date("2026-11-19 10:00"), transferSize: 10)]),
            at: date("2026-11-19 10:00"), calendar: calendar)

        let lines = history.csv(on: date("2026-11-19 20:00"), calendar: calendar)
            .split(separator: "\n")
        XCTAssertEqual(lines.first, "date,domain,received_bytes,sent_bytes")
        XCTAssertEqual(lines.count, 2)
        XCTAssertEqual(lines[1], "2026-11-19,a.example.com,10,0")

        let data = try JSONEncoder().encode(history)
        XCTAssertEqual(try JSONDecoder().decode(DomainTrafficHistory.self, from: data), history)
    }
}
