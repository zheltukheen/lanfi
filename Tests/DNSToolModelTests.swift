import XCTest
import LanFiCore

@MainActor
final class DNSToolModelTests: XCTestCase {
    nonisolated private static func lookupResult(host: String) -> DNSLookupResult {
        DNSLookupResult(
            host: host, resolver: "Cloudflare",
            records: [
                DNSRecord(name: host, type: .a, ttl: 60, value: "203.0.113.1")
            ],
            milliseconds: 5)
    }

    private actor Gate {
        private var continuations: [CheckedContinuation<Void, Never>] = []
        private var opened = false
        func wait() async {
            if opened { return }
            await withCheckedContinuation { continuations.append($0) }
        }
        func open() {
            opened = true
            let pending = continuations
            continuations = []
            for continuation in pending { continuation.resume() }
        }
    }

    func testNewLookupClearsPreviousComparison() async {
        let model = DNSToolModel()
        model.host = "example.com"
        model.type = .a
        model.comparisonRunner = { host, type in
            DNSComparison(
                host: host, type: type,
                entries: [
                    DNSComparisonEntry(
                        id: "cloudflare", name: "Cloudflare", transport: .udp, records: [],
                        milliseconds: 2, failure: nil)
                ])
        }
        model.lookupRunner = { host, _, _ in Self.lookupResult(host: host) }
        model.compare()
        while model.isComparing { await Task.yield() }
        XCTAssertNotNil(model.activeComparison)
        model.run()
        while model.isRunning { await Task.yield() }
        XCTAssertNil(model.comparison)
        XCTAssertNil(model.activeComparison)
        XCTAssertEqual(model.activeResult?.host, "example.com")
    }

    func testEditingQuestionHidesOldComparison() async {
        let model = DNSToolModel()
        model.host = "example.com"
        model.type = .a
        model.comparisonRunner = { host, type in
            DNSComparison(host: host, type: type, entries: [])
        }
        model.compare()
        while model.isComparing { await Task.yield() }
        XCTAssertNotNil(model.activeComparison)
        model.host = "other.example"
        XCTAssertNil(model.activeComparison)
        model.host = "example.com"
        model.type = .aaaa
        XCTAssertNil(model.activeComparison)
    }

    func testStaleLookupAfterClearAndNewQuestionIsDropped() async {
        let model = DNSToolModel()
        let gate = Gate()
        let first = FlagBox(value: true)
        model.host = "example.com"
        model.type = .a
        model.lookupRunner = { host, _, _ in
            if first.value { await gate.wait() }
            return Self.lookupResult(host: host)
        }
        model.run()
        while !model.isRunning { await Task.yield() }
        model.clear()
        first.value = false
        model.host = "other.example"
        model.run()
        while model.isRunning { await Task.yield() }
        await gate.open()
        for _ in 0..<30 { await Task.yield() }
        XCTAssertEqual(model.result?.host, "other.example")
        XCTAssertEqual(model.activeResult?.host, "other.example")
    }
}

private final class FlagBox: @unchecked Sendable {
    var value: Bool
    init(value: Bool) { self.value = value }
}
