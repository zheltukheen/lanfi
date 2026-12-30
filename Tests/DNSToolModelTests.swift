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

    func testInvalidCustomResolverNeverFallsBackToSystem() {
        let model = DNSToolModel()
        model.host = "example.com"
        model.resolverChoice = "custom"
        model.customResolver = "dns.example.com"
        XCTAssertNil(model.resolver)

        model.run()
        XCTAssertFalse(model.isRunning)
        XCTAssertNotNil(model.errorMessage)
        XCTAssertNil(model.result)
        XCTAssertNil(model.activeResult)
        XCTAssertNil(model.copyScope)
        XCTAssertNil(model.copyDocument)
    }

    func testSuccessfulLookupCopyKeepsLongTXTAndScope() async {
        let model = DNSToolModel()
        let longTXT = String(repeating: "v=spf1 include:_spf.example.com ", count: 8)
        model.host = "example.com"
        model.type = .txt
        model.resolverChoice = "cloudflare"
        model.lookupRunner = { host, type, resolver in
            DNSLookupResult(
                host: host, resolver: resolver.name,
                records: [
                    DNSRecord(name: host, type: type, ttl: 300, value: longTXT)
                ], milliseconds: 7)
        }
        model.run()
        while model.isRunning { await Task.yield() }

        XCTAssertNil(model.errorMessage)
        XCTAssertEqual(model.activeResolverLabel, "Cloudflare")
        XCTAssertEqual(model.copyScope, .lookup)
        let document = model.copyDocument
        XCTAssertEqual(document?.scope, .lookup)
        XCTAssertEqual(document?.lineCount, 3)
        XCTAssertTrue(document?.text.contains("example.com · TXT · Cloudflare · 7 ms") == true)
        XCTAssertTrue(document?.text.contains(longTXT) == true)
    }

    func testSystemLookupNamesItsSourceInTheResultAndCopy() async {
        let model = DNSToolModel()
        model.host = "example.com"
        model.type = .aaaa
        model.resolverChoice = "system"
        model.lookupRunner = { host, type, _ in
            DNSLookupResult(
                host: host, resolver: "System",
                records: [
                    DNSRecord(
                        name: host, type: type, ttl: 60, value: "2001:db8:0:0:0:0:0:1")
                ], milliseconds: 3)
        }
        model.run()
        while model.isRunning { await Task.yield() }

        XCTAssertEqual(model.activeResolverLabel, DNSResolverSource.systemLabel)
        XCTAssertTrue(model.copyDocument?.text.contains(DNSResolverSource.systemLabel) == true)
        XCTAssertTrue(model.copyDocument?.text.contains("2001:db8:0:0:0:0:0:1") == true)
    }

    func testNXDOMAINReportsAnErrorWithoutAResultOrCopy() async {
        let model = DNSToolModel()
        model.host = "missing.example"
        model.type = .a
        model.lookupRunner = { _, _, _ in throw DNSClientError.serverStatus(3) }
        model.run()
        while model.isRunning { await Task.yield() }

        XCTAssertEqual(model.errorMessage, "The resolver answered with status 3.")
        XCTAssertNil(model.result)
        XCTAssertNil(model.activeResult)
        XCTAssertNil(model.copyScope)
        XCTAssertNil(model.copyDocument)
    }

    func testEmptyAnswerIsShownAsEmptyNotAsAnError() async {
        let model = DNSToolModel()
        model.host = "example.com"
        model.type = .aaaa
        model.resolverChoice = "cloudflare"
        model.lookupRunner = { host, _, resolver in
            DNSLookupResult(
                host: host, resolver: resolver.name, records: [], milliseconds: 4)
        }
        model.run()
        while model.isRunning { await Task.yield() }

        XCTAssertNil(model.errorMessage)
        XCTAssertEqual(model.activeResult?.records.count, 0)
        XCTAssertEqual(model.copyScope, .lookup)
        XCTAssertEqual(model.copyDocument?.lineCount, 2)
    }

    func testPartialComparisonCopyUsesComparisonScopeAndCountsLines() async {
        let model = DNSToolModel()
        model.host = "example.com"
        model.type = .a
        model.comparisonRunner = { host, type in
            DNSComparison(
                host: host, type: type,
                entries: [
                    DNSComparisonEntry(
                        id: "udp:cloudflare", name: "Cloudflare", transport: .udp,
                        records: [
                            DNSRecord(
                                name: host, type: type, ttl: 60, value: "203.0.113.1")
                        ],
                        milliseconds: 4, failure: nil),
                    DNSComparisonEntry(
                        id: "doh:google", name: "Google DoH", transport: .doh, records: [],
                        milliseconds: 4000, failure: "timed out"),
                ])
        }
        model.compare()
        while model.isComparing { await Task.yield() }

        XCTAssertEqual(model.copyScope, .comparison)
        let document = model.copyDocument
        XCTAssertEqual(document?.scope, .comparison)
        XCTAssertEqual(document?.lineCount, 7)
        XCTAssertTrue(document?.text.contains("1 of 2 did not answer") == true)
        XCTAssertTrue(document?.text.contains("! timed out") == true)
    }

    func testMailWithoutMXKeepsAuthenticationAndReportSeparate() async {
        let model = DNSToolModel()
        model.host = "example.com"
        model.tab = .mail
        model.resolverChoice = "cloudflare"
        model.mailRunner = { domain, _ in
            DNSMailAnalyzer.analyze(
                domain: domain, mx: [], txt: ["v=spf1 -all"],
                dmarc: ["v=DMARC1; p=reject; rua=mailto:dmarc@example.com"],
                dkim: ["default": ["v=DKIM1; k=rsa; p=abc"]])
        }

        model.run()
        while model.isRunning { await Task.yield() }

        XCTAssertEqual(model.activeMailReport?.hasMX, false)
        XCTAssertEqual(model.activeMailReport?.hasSPF, true)
        XCTAssertEqual(model.activeMailReport?.hasDMARC, true)
        XCTAssertEqual(model.activeMailReport?.hasDKIM, true)
        XCTAssertEqual(model.activeMailReport?.issues.count, 1)
        XCTAssertEqual(model.copyScope, .mailAuthentication)
        XCTAssertEqual(model.copyDocument?.lineCount, 9)
        XCTAssertTrue(model.copyDocument?.text.contains("LanFi mail authentication") == true)
        XCTAssertTrue(model.copyDocument?.text.contains("No MX") == true)

        XCTAssertEqual(model.mailReportDocument?.scope, .mailReport)
        XCTAssertEqual(model.mailReportDocument?.lineCount, 9)
        XCTAssertTrue(model.mailReportDocument?.text.contains("LanFi mail report example.com") == true)
        XCTAssertEqual(model.copyScope, .mailAuthentication)

        model.host = "other.example"
        XCTAssertNil(model.activeMailReport)
        XCTAssertNil(model.copyScope)
        model.host = "example.com"
        XCTAssertNotNil(model.activeMailReport)
        model.resolverChoice = "google"
        XCTAssertNil(model.activeMailReport, "a report from Cloudflare is not shown as Google")
        XCTAssertNil(model.mailReportDocument)
        model.resolverChoice = "cloudflare"
        XCTAssertEqual(model.mailReportDocument?.scope, .mailReport)
        XCTAssertEqual(model.copyScope, .mailAuthentication)
    }

    func testStaleMailResultAfterHostEditIsDropped() async {
        let model = DNSToolModel()
        let gate = Gate()
        let first = FlagBox(value: true)
        model.host = "example.com"
        model.tab = .mail
        model.mailRunner = { domain, _ in
            if first.value { await gate.wait() }
            return DNSMailAnalyzer.analyze(
                domain: domain, mx: [], txt: [], dmarc: [], dkim: [:])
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
        XCTAssertEqual(model.activeMailReport?.domain, "other.example")
        XCTAssertEqual(model.mailReport?.domain, "other.example")
    }

    func testDNSSectionsUseHistoryAndPreservePropagationAlias() {
        var history = ToolHistory(.dnsLookup)
        for section in DNSSection.allCases {
            let visit = section.visit
            history.visit(visit.tool, subroute: visit.subroute)
            XCTAssertEqual(DNSSection(visit: history.current), section)
        }
        for section in DNSSection.allCases.dropLast().reversed() {
            history.goBack()
            XCTAssertEqual(DNSSection(visit: history.current), section)
        }
        XCTAssertEqual(DNSSection.propagation.visit.tool, .dnsPropagation)
        XCTAssertEqual(DNSSection(visit: ToolVisit(tool: .dnsLookup, subroute: "reports")), .mail)
        XCTAssertEqual(DNSSection(visit: ToolVisit(tool: .dnsLookup, subroute: "invalid")), .records)
    }
}

private final class FlagBox: @unchecked Sendable {
    var value: Bool
    init(value: Bool) { self.value = value }
}
