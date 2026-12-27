import XCTest
import LanFiCore

final class DNSPresentationTests: XCTestCase {
    func testLookupCopyKeepsALongTXTValueAndCountsLines() {
        let longTXT = String(repeating: "v=spf1 include:_spf.example.com ", count: 8)
        let record = DNSRecord(
            name: "example.com", type: .txt, ttl: 300, value: longTXT)
        XCTAssertTrue(DNSRecordPresentation.isLong(record))

        let document = DNSLookupCopy.document(
            host: "example.com", type: .txt, resolver: "Cloudflare",
            milliseconds: 12, records: [record])

        XCTAssertEqual(document.scope, .lookup)
        XCTAssertEqual(document.lineCount, 3)
        XCTAssertTrue(document.text.contains("example.com · TXT · Cloudflare · 12 ms"))
        XCTAssertTrue(document.text.contains(longTXT), "the full value stays in the copy")
        XCTAssertEqual(
            document.text.split(separator: "\n", omittingEmptySubsequences: false).count,
            document.lineCount)
    }

    func testMailAuthenticationAndReportHaveSeparateScopesAndLineCounts() {
        let report = DNSMailAnalyzer.analyze(
            domain: "example.com", mx: [], txt: ["v=spf1 -all"],
            dmarc: ["v=DMARC1; p=reject; rua=mailto:dmarc@example.com"],
            dkim: ["default": ["v=DKIM1; k=rsa; p=abc"]])

        let authentication = DNSMailCopy.document(report: report, scope: .mailAuthentication)
        XCTAssertEqual(authentication.scope, .mailAuthentication)
        XCTAssertTrue(authentication.text.contains("LanFi mail authentication example.com"))
        XCTAssertFalse(authentication.text.contains("LanFi mail report"))
        // Header, blank, MX, SPF, DMARC, DKIM, Checks, blank, one issue.
        XCTAssertEqual(authentication.lineCount, 9)
        XCTAssertTrue(authentication.text.contains("No MX"))

        let full = DNSMailCopy.document(report: report, scope: .mailReport)
        XCTAssertEqual(full.scope, .mailReport)
        XCTAssertTrue(full.text.contains("LanFi mail report example.com"))
        XCTAssertEqual(full.lineCount, authentication.lineCount)
        XCTAssertTrue(full.text.contains("DMARC: v=DMARC1; p=reject"))
    }

    func testSystemSourceIsNamedInsteadOfGenericSystem() {
        XCTAssertEqual(
            DNSResolverSource.label(resolverID: "system", fallbackName: "System"),
            DNSResolverSource.systemLabel)
        XCTAssertTrue(DNSResolverSource.systemLabel.contains("macOS"))
        XCTAssertEqual(
            DNSResolverSource.label(resolverID: "cloudflare", fallbackName: "Cloudflare"),
            "Cloudflare")
    }

    func testRequestKeyMatchesHostCaseInsensitivelyAndResolverByID() {
        let key = DNSRequestKey(host: "Example.COM", type: .a, resolverID: "cloudflare")
        XCTAssertTrue(key.matches(host: "example.com", type: .a, resolverID: "cloudflare"))
        XCTAssertFalse(key.matches(host: "example.com", type: .aaaa, resolverID: "cloudflare"))
        XCTAssertFalse(key.matches(host: "example.com", type: .a, resolverID: "google"))
    }
}
