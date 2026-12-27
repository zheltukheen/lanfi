import XCTest
import LanFiCore

final class DNSPropagationTests: XCTestCase {

    func testSummaryMatchesExpectedValues() {
        let results = [
            result(.cloudflare, ["8.8.8.8"], error: nil),
            result(.google, ["8.8.8.8"], error: nil),
            result(DNSResolver(id: "q", name: "Q", address: "9.9.9.9"), ["1.1.1.1"], error: nil),
        ]
        let summary = DNSPropagationSummary(expected: "8.8.8.8", results: results)
        XCTAssertEqual(summary.successfulCount, 3)
        XCTAssertEqual(summary.matchingCount, 2)
        XCTAssertFalse(summary.allMatch)
        XCTAssertFalse(summary.consistent)
    }

    func testSummaryConsistentWhenAllAnswersAgree() {
        let results = [
            result(.cloudflare, ["8.8.8.8", "8.8.4.4"], error: nil),
            result(.google, ["8.8.4.4", "8.8.8.8"], error: nil),
        ]
        let summary = DNSPropagationSummary(expected: "", results: results)
        XCTAssertTrue(summary.consistent)
        XCTAssertEqual(summary.matchingCount, 0)
        XCTAssertFalse(summary.allMatch)
    }

    func testResolverListIsUnique() {
        let ids = DNSResolver.propagation.map(\.id)
        XCTAssertEqual(ids.count, Set(ids).count)
        XCTAssertGreaterThanOrEqual(ids.count, 4)
    }

    func testSummarySeparatesAnswerEmptyAndFailure() {
        let results = [
            result(.cloudflare, ["198.51.100.1"], error: nil),
            result(.google, [], error: nil),
            result(
                DNSResolver(id: "q", name: "Quad9", address: "9.9.9.9"), [],
                error: "The DNS server did not answer in time."),
        ]
        let summary = DNSPropagationSummary(expected: "198.51.100.1", results: results)

        XCTAssertEqual(results[0].state, .answered)
        XCTAssertEqual(results[1].state, .empty)
        XCTAssertEqual(results[2].state, .failed)
        XCTAssertEqual(summary.successfulCount, 1)
        XCTAssertEqual(summary.emptyCount, 1)
        XCTAssertEqual(summary.failedCount, 1)
        XCTAssertEqual(summary.actualAnswers, ["198.51.100.1"])
        XCTAssertEqual(summary.expectedValue, "198.51.100.1")
        XCTAssertEqual(summary.matchingCount, 1)
        XCTAssertEqual(results[1].actualAnswerText, String(localized: "No records"))
        XCTAssertTrue(results[2].actualAnswerText.contains("did not answer"))
    }

    func testCopyDocumentIncludesExpectedTransportAndStates() {
        let results = [
            result(.cloudflare, ["198.51.100.1"], error: nil),
            result(.google, [], error: nil),
            DNSPropagationResult(
                resolver: DNSResolver(id: "q", name: "Quad9", address: "9.9.9.9"),
                records: [], milliseconds: 0, error: "timed out"),
        ]
        let document = DNSPropagationCopy.document(
            host: "example.com", type: .a, expected: "198.51.100.1", results: results)

        XCTAssertEqual(document.scope, .propagation)
        // Header, blank, Expected, 3 results, blank, summary.
        XCTAssertEqual(document.lineCount, 8)
        XCTAssertTrue(document.text.contains("Expected: 198.51.100.1"))
        XCTAssertTrue(document.text.contains("Cloudflare\t1.1.1.1\tUDP · 53"))
        XCTAssertTrue(document.text.contains("Failed\t! timed out"))
        XCTAssertTrue(document.text.contains("1/3 answered · 1 failed · 1 empty"))
    }

    private func result(
        _ resolver: DNSResolver, _ values: [String], error: String?
    ) -> DNSPropagationResult {
        DNSPropagationResult(
            resolver: resolver,
            records: values.map {
                DNSRecord(name: "example.com", type: .a, ttl: 300, value: $0)
            },
            milliseconds: 10,
            error: error
        )
    }
}

@MainActor
final class DNSPropagationModelTests: XCTestCase {
    func testProgressCountComesFromTheFixtureSet() async {
        let model = DNSPropagationToolModel()
        let gate = PropGate()
        model.host = "example.com"
        model.type = .a
        model.resolvers = [.cloudflare, .google]
        model.lookupRunner = { _, _, resolver in
            await gate.wait(resolver.id)
            return DNSLookupResult(
                host: "example.com", resolver: resolver.name,
                records: [
                    DNSRecord(
                        name: "example.com", type: .a, ttl: 60,
                        value: resolver.id == "cloudflare" ? "203.0.113.1" : "203.0.113.2")
                ],
                milliseconds: 5)
        }

        model.run()
        XCTAssertEqual(model.progress.total, 2)
        await gate.open("cloudflare")
        while model.results.count < 1 { await Task.yield() }
        XCTAssertEqual(model.progress.completed, 1)
        XCTAssertEqual(model.progress.total, 2)
        XCTAssertTrue(model.isRunning)
        XCTAssertEqual(model.results.first?.resolver.id, "cloudflare")

        await gate.open("google")
        while model.isRunning { await Task.yield() }
        XCTAssertEqual(model.progress.completed, 2)
        XCTAssertEqual(model.results.map(\.resolver.id), ["cloudflare", "google"])
    }

    func testFixtureResultsKeepEmptyAndFailureApart() async {
        let model = DNSPropagationToolModel()
        model.host = "example.com"
        model.type = .a
        model.expected = "198.51.100.1"
        model.resolvers = [
            .cloudflare, .google,
            DNSResolver(id: "q", name: "Quad9", address: "9.9.9.9"),
        ]
        model.lookupRunner = { host, type, resolver in
            switch resolver.id {
            case "cloudflare":
                return DNSLookupResult(
                    host: host, resolver: resolver.name,
                    records: [
                        DNSRecord(
                            name: host, type: type, ttl: 60, value: "198.51.100.1")
                    ], milliseconds: 8)
            case "google":
                return DNSLookupResult(
                    host: host, resolver: resolver.name, records: [], milliseconds: 12)
            default:
                throw DNSClientError.timeout
            }
        }

        model.run()
        while model.isRunning { await Task.yield() }

        XCTAssertEqual(model.results.map(\.state), [.answered, .empty, .failed])
        XCTAssertEqual(model.summary.matchingCount, 1)
        XCTAssertEqual(model.summary.emptyCount, 1)
        XCTAssertEqual(model.summary.failedCount, 1)
        XCTAssertEqual(model.results[1].actualAnswerText, String(localized: "No records"))
        XCTAssertTrue(model.results[2].actualAnswerText.contains("did not answer"))

        let document = DNSPropagationCopy.document(
            host: model.host, type: model.type, expected: model.expected, results: model.results)
        XCTAssertEqual(document.lineCount, 8)
    }

    func testStopDropsLateFixtureResults() async {
        let model = DNSPropagationToolModel()
        let gate = PropGate()
        model.host = "example.com"
        model.resolvers = [.cloudflare, .google]
        model.lookupRunner = { _, _, resolver in
            await gate.wait(resolver.id)
            return DNSLookupResult(
                host: "example.com", resolver: resolver.name,
                records: [DNSRecord(name: "example.com", type: .a, ttl: 60, value: "203.0.113.1")],
                milliseconds: 5)
        }

        model.run()
        model.stop()
        XCTAssertFalse(model.isRunning)
        await gate.open("cloudflare")
        await gate.open("google")
        for _ in 0..<30 { await Task.yield() }
        XCTAssertTrue(model.results.isEmpty)
    }

    func testEmptyResolverSetIsRejectedWithoutRunning() {
        let model = DNSPropagationToolModel()
        model.resolvers = []
        model.run()
        XCTAssertNotNil(model.errorMessage)
        XCTAssertFalse(model.isRunning)
        XCTAssertEqual(model.progress.total, 0)
    }
}

private actor PropGate {
    private var opened: Set<String> = []
    private var continuations: [String: [CheckedContinuation<Void, Never>]] = [:]

    func wait(_ id: String) async {
        if opened.contains(id) { return }
        await withCheckedContinuation { continuation in
            continuations[id, default: []].append(continuation)
        }
    }

    func open(_ id: String) {
        opened.insert(id)
        let pending = continuations[id] ?? []
        continuations[id] = []
        for continuation in pending { continuation.resume() }
    }
}
