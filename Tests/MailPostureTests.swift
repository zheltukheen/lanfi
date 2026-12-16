import XCTest

final class MailPostureTests: XCTestCase {
    func testIdenticalPostureReportsNothing() {
        let posture = MailPosture(
            mx: ["mx1.example.com"], spf: "v=spf1 -all", dmarcPolicy: "reject",
            dkimSelectors: ["s1"])

        XCTAssertNil(MailPostureWatcher.compare(previous: posture, current: posture))
    }

    func testWeakerDMARCAndRemovedRecordsAreRegressions() {
        let before = MailPosture(
            mx: ["mx1.example.com", "mx2.example.com"], spf: "v=spf1 -all",
            dmarcPolicy: "reject", dkimSelectors: ["s1", "s2"])
        let after = MailPosture(
            mx: ["mx1.example.com"], spf: nil, dmarcPolicy: "none", dkimSelectors: ["s1"])

        let change = MailPostureWatcher.compare(previous: before, current: after)

        XCTAssertEqual(change?.isRegression, true)
        XCTAssertEqual(change?.lines.count, 4)
        XCTAssertTrue(change?.lines.joined().contains("reject") ?? false)
        XCTAssertTrue(change?.lines.joined().contains("none") ?? false)
        XCTAssertTrue(change?.lines.joined().contains("s2") ?? false)
    }

    func testAddedRecordsAreNotRegressions() {
        let before = MailPosture(mx: ["mx1.example.com"])
        let after = MailPosture(
            mx: ["mx1.example.com"], spf: "v=spf1 include:_spf.example.com ~all",
            dmarcPolicy: "quarantine", dkimSelectors: ["s1"])

        let change = MailPostureWatcher.compare(previous: before, current: after)

        XCTAssertEqual(change?.isRegression, false)
        XCTAssertEqual(change?.lines.count, 3)
    }

    func testStrongerDMARCPolicyIsNotARegression() {
        let before = MailPosture(mx: ["mx1.example.com"], dmarcPolicy: "quarantine")
        let after = MailPosture(mx: ["mx1.example.com"], dmarcPolicy: "reject")

        let change = MailPostureWatcher.compare(previous: before, current: after)

        XCTAssertEqual(change?.isRegression, false)
        XCTAssertEqual(change?.lines.count, 1)
    }

    func testPostureIsNormalisedFromTheReport() {
        let report = DNSMailAnalyzer.analyze(
            domain: "example.com",
            mx: ["MX2.EXAMPLE.COM", "mx1.example.com"],
            txt: ["v=spf1 -all"],
            dmarc: ["v=DMARC1; p=reject; rua=mailto:dmarc@example.com"],
            dkim: ["S1": ["v=DKIM1; k=rsa; p=abc"]]
        )

        let posture = MailPosture(report: report)

        XCTAssertEqual(posture.mx, ["mx1.example.com", "mx2.example.com"])
        XCTAssertEqual(posture.spf, "v=spf1 -all")
        XCTAssertEqual(posture.dmarcPolicy, "reject")
        XCTAssertEqual(posture.dkimSelectors, ["S1"])
    }
}
