import XCTest

final class ToolVisitTests: XCTestCase {
    func testSameToolDifferentSubrouteRecordsVisit() {
        var history = ToolHistory(.visualTraceroute)
        history.visit(.visualTraceroute, subroute: "mtr")
        XCTAssertEqual(history.current.tool, .visualTraceroute)
        XCTAssertEqual(history.current.subroute, "mtr")
        XCTAssertEqual(history.back, [ToolVisit(tool: .visualTraceroute)])
    }

    func testSameToolAndSubrouteDoesNotRecordVisit() {
        var history = ToolHistory(.visualTraceroute)
        history.visit(.visualTraceroute, subroute: nil)
        XCTAssertEqual(history.back, [])
    }

    func testUpdateSubrouteDoesNotRecordVisit() {
        var history = ToolHistory(.dnsLookup)
        history.updateSubroute("propagation")
        XCTAssertEqual(history.current.subroute, "propagation")
        XCTAssertEqual(history.back, [])
    }

    func testBackAndForwardRestoreSubroute() {
        var history = ToolHistory(.visualTraceroute)
        history.visit(.visualTraceroute, subroute: "mtr")
        history.goBack()
        XCTAssertEqual(history.current.subroute, nil)
        history.goForward()
        XCTAssertEqual(history.current.subroute, "mtr")
    }
}
