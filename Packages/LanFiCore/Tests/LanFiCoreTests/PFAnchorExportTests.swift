import XCTest
import LanFiCore

final class PFAnchorExportTests: XCTestCase {
    func testExportsOnlyScopesPFCannotExpress() {
        let rules = [
            ConnectionBlockRule(scope: .remoteHost, value: "1.1.1.1"),
            ConnectionBlockRule(scope: .port, value: "443"),
            ConnectionBlockRule(scope: .user, value: "demo"),
            ConnectionBlockRule(scope: .application, value: "Safari"),
            ConnectionBlockRule(scope: .process, value: "Safari"),
            ConnectionBlockRule(scope: .pid, value: "42"),
        ]
        let plan = PFAnchorExporter.plan(for: rules)
        XCTAssertEqual(plan.lines.count, 3)
        XCTAssertEqual(plan.unsupportedCount, 3)
        XCTAssertEqual(plan.skippedDisabledCount, 0)
        XCTAssertTrue(plan.lines.contains("block drop out quick proto { tcp udp } to 1.1.1.1"))
        XCTAssertTrue(plan.lines.contains("block drop out quick proto { tcp udp } to any port 443"))
        XCTAssertTrue(plan.lines.contains("block drop out quick user demo"))
    }

    func testDisabledAndInvalidValuesAreNotEmitted() {
        var disabled = ConnectionBlockRule(scope: .port, value: "443")
        disabled.isEnabled = false
        let rules = [
            disabled,
            ConnectionBlockRule(scope: .port, value: "99999"),
            ConnectionBlockRule(scope: .port, value: "80; rm -rf /"),
            ConnectionBlockRule(scope: .remoteHost, value: "1.1.1.1\nblock all"),
            ConnectionBlockRule(scope: .remoteHost, value: "example.com"),
            ConnectionBlockRule(scope: .user, value: "demo user"),
        ]
        let plan = PFAnchorExporter.plan(for: rules)
        XCTAssertEqual(
            plan.lines,
            [
                "block drop out quick proto { tcp udp } to example.com"
            ])
        XCTAssertEqual(plan.skippedDisabledCount, 1)
    }

    func testDuplicateRulesAreEmittedOnceInStableOrder() {
        let rules = [
            ConnectionBlockRule(scope: .port, value: "443"),
            ConnectionBlockRule(scope: .port, value: "80"),
            ConnectionBlockRule(scope: .port, value: "443"),
        ]
        let plan = PFAnchorExporter.plan(for: rules)
        XCTAssertEqual(
            Set(plan.lines),
            Set([
                "block drop out quick proto { tcp udp } to any port 80",
                "block drop out quick proto { tcp udp } to any port 443",
            ]))
        XCTAssertEqual(plan.lines.count, 2)
    }

    func testAnchorTextCarriesTheLoadCommandAndNeverRunsIt() {
        let plan = PFAnchorExporter.plan(for: [
            ConnectionBlockRule(scope: .remoteHost, value: "1.1.1.1")
        ])
        XCTAssertTrue(plan.text.contains("pfctl -a com.lanfi.rules -f"))
        XCTAssertTrue(plan.text.contains("stay advisory"))
        XCTAssertTrue(plan.text.contains(plan.anchorReference))
        XCTAssertEqual(plan.anchorReference, "anchor \"com.lanfi.rules\"")
        XCTAssertEqual(
            plan.loadCommand(path: "/tmp/lanfi.conf"),
            "pfctl -a com.lanfi.rules -f /tmp/lanfi.conf")
    }

    func testPlanForRulesWithoutExportableScopesIsEmpty() {
        let plan = PFAnchorExporter.plan(for: [
            ConnectionBlockRule(scope: .application, value: "Safari"),
            ConnectionBlockRule(scope: .process, value: "Safari"),
        ])
        XCTAssertTrue(plan.isEmpty)
        XCTAssertEqual(plan.unsupportedCount, 2)
    }
}
