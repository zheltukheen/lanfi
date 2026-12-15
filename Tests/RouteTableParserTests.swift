import XCTest
import LanFiCore

final class RouteTableParserTests: XCTestCase {

    func testParsesIPv4Routes() {
        let text = """
            Routing tables

            Internet:
            Destination        Gateway            Flags        Netif Expire
            default            192.168.0.1        UGScg        en0
            127                127.0.0.1          UCS          lo0
            192.168.0          link#5             UCS          en0      !
            192.168.0.1        10:27:f5:a6:2d:52  UHLWIir     en0      1190
            """
        let routes = RouteTableParser.parse(text)
        XCTAssertEqual(routes.count, 4)
        XCTAssertEqual(routes[0].destination, "default")
        XCTAssertEqual(routes[0].gateway, "192.168.0.1")
        XCTAssertEqual(routes[0].interface, "en0")
        XCTAssertTrue(routes[0].isDefault)
        XCTAssertEqual(routes[2].flags, "UCS")
    }

    func testDiffReportsAddedRemovedAndChangedRoutes() {
        let at = Date(timeIntervalSince1970: 1_000)
        let before = [
            route("default", "192.168.0.1", "en0"),
            route("10.0.0", "link#5", "en0"),
            route("192.168.1", "192.168.0.254", "en0"),
        ]
        let after = [
            route("default", "192.168.1.1", "en1"),
            route("192.168.1", "192.168.0.254", "en0"),
            route("172.16.0", "192.168.0.1", "en0"),
        ]

        let changes = RouteTableChangeDetector.diff(from: before, to: after, at: at)
        XCTAssertEqual(changes.map(\.destination), ["10.0.0", "172.16.0", "default"])
        XCTAssertEqual(changes.map(\.kind), [.removed, .added, .changed])

        let changed = changes[2]
        XCTAssertEqual(changed.oldGateway, "192.168.0.1")
        XCTAssertEqual(changed.newGateway, "192.168.1.1")
        XCTAssertEqual(changed.oldInterface, "en0")
        XCTAssertEqual(changed.newInterface, "en1")
        XCTAssertFalse(changed.summary.isEmpty)
    }

    func testIdenticalTablesHaveNoChanges() {
        let routes = [route("default", "192.168.0.1", "en0")]
        let at = Date(timeIntervalSince1970: 1_000)
        XCTAssertTrue(RouteTableChangeDetector.diff(from: routes, to: routes, at: at).isEmpty)
    }

    func testFirstReadIsTheBaselineAndAnEmptyTableKeepsTheLog() {
        let at = Date(timeIntervalSince1970: 1_000)
        var log = RouteTableChangeLog()
        XCTAssertTrue(log.observe([route("default", "192.168.0.1", "en0")], at: at).isEmpty)
        XCTAssertTrue(log.entries.isEmpty)

        let changes = log.observe([route("default", "192.168.1.1", "en1")], at: at)
        XCTAssertEqual(changes.count, 1)
        XCTAssertEqual(log.entries.count, 1)

        XCTAssertTrue(log.observe([], at: at).isEmpty)
        XCTAssertEqual(log.entries.count, 1)
    }

    func testLogKeepsNewestFirstAndCapsAtCapacity() {
        let at = Date(timeIntervalSince1970: 1_000)
        var log = RouteTableChangeLog()
        _ = log.observe([route("default", "192.168.0.1", "en0")], at: at)
        for step in 1...3 {
            _ = log.observe(
                [route("default", "192.168.\(step).1", "en0")], at: at)
        }
        XCTAssertEqual(log.entries.count, 3)
        XCTAssertEqual(log.entries.first?.newGateway, "192.168.3.1")
    }

    private func route(_ destination: String, _ gateway: String, _ interface: String) -> NetworkRoute {
        NetworkRoute(
            destination: destination, gateway: gateway, flags: "UGScg", interface: interface,
            expire: nil)
    }
}
