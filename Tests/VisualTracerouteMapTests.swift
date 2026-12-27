import LanFiCore
import XCTest

@testable import LanFi

final class VisualTracerouteMapTests: XCTestCase {
    private func geo(_ ip: String, city: String = "City", country: String = "Country")
        -> GeoIPReport
    {
        GeoIPReport(
            query: ip, ip: ip, type: "IPv4", continent: "", country: country, countryCode: "CC",
            flag: "", region: "", city: city, latitude: 1, longitude: 2, asn: nil,
            organization: "", isp: "", timezone: "", utcOffset: "")
    }

    private func hop(_ ttl: Int, _ address: String?, geo: GeoIPReport? = nil, ms: Double? = 10)
        -> VisualTracerouteHop
    {
        let trace = TracerouteHop(
            ttl: ttl, address: address, milliseconds: ms.map { [$0] } ?? [],
            timedOut: address == nil)
        return VisualTracerouteHop(hop: trace, geo: geo)
    }

    func testOneHopAndDestinationBecomeSeparatePins() {
        let destination = geo("203.0.113.9", city: "Target City")
        let snapshot = VisualRouteMapSnapshot(
            origin: nil,
            destination: destination,
            hops: [hop(4, "203.0.113.1", geo: geo("203.0.113.1", city: "First City"))],
            currentTTL: nil,
            routeHost: "target.example")

        XCTAssertEqual(snapshot.nodes.map(\.id), ["hop-4", "destination"])
        XCTAssertEqual(snapshot.mappedHopCount, 1)
        XCTAssertEqual(snapshot.lastLocatedHop?.id, 4)
        XCTAssertTrue(snapshot.nodes[0].title.contains("First City"))
        XCTAssertEqual(snapshot.nodes[1].title, "target.example")
        XCTAssertFalse(snapshot.hasEstimatedLinks)
    }

    func testDestinationIsNotAddedTwiceWhenTheHopAlreadyHasItsIP() {
        let destination = geo("203.0.113.9")
        let snapshot = VisualRouteMapSnapshot(
            origin: nil, destination: destination,
            hops: [hop(1, "203.0.113.9", geo: destination)],
            currentTTL: nil, routeHost: "target.example")

        XCTAssertEqual(snapshot.nodes.map(\.id), ["hop-1"])
    }

    func testTwentyHopsKeepAllNodesAndMarkCurrentHop() {
        let hops = (1...20).map { ttl in
            hop(ttl, "203.0.113.\(ttl)", geo: geo("203.0.113.\(ttl)"))
        }
        let snapshot = VisualRouteMapSnapshot(
            origin: geo("198.51.100.1"), destination: nil, hops: hops, currentTTL: 12,
            routeHost: "target.example")

        XCTAssertEqual(snapshot.nodes.filter { $0.kind == .hop }.count, 20)
        XCTAssertEqual(snapshot.nodes.first(where: { $0.id == "origin" })?.kind, .origin)
        XCTAssertEqual(snapshot.nodes.filter(\.isCurrent).map(\.ttl), [12])
        XCTAssertEqual(snapshot.links.count, 20)
        XCTAssertTrue(snapshot.links.allSatisfy { !$0.isEstimated })
    }

    func testTimeoutsAndPrivateHopsStayOutOfTheMapButNotOutOfTheRoute() {
        let snapshot = VisualRouteMapSnapshot(
            origin: nil,
            destination: nil,
            hops: [
                hop(1, nil),
                hop(2, "10.0.0.1"),
                hop(3, "203.0.113.7", geo: geo("203.0.113.7", city: "Public")),
            ],
            currentTTL: nil,
            routeHost: "target.example")

        XCTAssertEqual(snapshot.nodes.map(\.id), ["hop-3"])
        XCTAssertTrue(snapshot.links.isEmpty)
        XCTAssertEqual(snapshot.lastLocatedHop?.id, 3)
        XCTAssertFalse(snapshot.hasEstimatedLinks)
    }

    func testGapBetweenLocatedHopsIsAnEstimatedLeg() {
        let snapshot = VisualRouteMapSnapshot(
            origin: geo("198.51.100.1"),
            destination: nil,
            hops: [
                hop(1, "203.0.113.1", geo: geo("203.0.113.1")),
                hop(2, nil),
                hop(3, "203.0.113.3", geo: geo("203.0.113.3")),
                hop(4, "203.0.113.4", geo: geo("203.0.113.4")),
            ],
            currentTTL: nil,
            routeHost: "target.example")

        XCTAssertEqual(snapshot.links.map(\.ttl), [1, 3, 4])
        XCTAssertEqual(snapshot.links.map(\.isEstimated), [false, true, false])
        XCTAssertTrue(snapshot.hasEstimatedLinks)
    }

    func testOriginLinkToALaterFirstHopIsEstimated() {
        let snapshot = VisualRouteMapSnapshot(
            origin: geo("198.51.100.1"),
            destination: nil,
            hops: [hop(5, "203.0.113.5", geo: geo("203.0.113.5"))],
            currentTTL: nil,
            routeHost: "target.example")

        XCTAssertEqual(snapshot.links.count, 1)
        XCTAssertTrue(snapshot.links[0].isEstimated)
    }

    func testTwoHopsWithTheSameNameKeepTheirOwnPinsAndLeg() {
        let first = geo("203.0.113.1", city: "Same City")
        let second = geo("203.0.113.2", city: "Same City")
        let snapshot = VisualRouteMapSnapshot(
            origin: nil,
            destination: nil,
            hops: [hop(1, "203.0.113.1", geo: first), hop(2, "203.0.113.2", geo: second)],
            currentTTL: nil,
            routeHost: "target.example")

        XCTAssertEqual(snapshot.nodes.map(\.id), ["hop-1", "hop-2"])
        XCTAssertEqual(snapshot.nodes.map(\.title), ["1. Same City, Country", "2. Same City, Country"])
        XCTAssertEqual(snapshot.links.count, 1)
        XCTAssertEqual(snapshot.links[0].ttl, 2)
        XCTAssertFalse(snapshot.links[0].isEstimated)
    }

    func testCameraFitsOnlyOnNewTraceExplicitFitOrSelection() {
        var camera = VisualRouteMapCameraState()
        XCTAssertEqual(
            camera.event(focusToken: nil, fitRequest: 0, selectedTTL: nil), .keep)

        let started = Date()
        XCTAssertEqual(
            camera.event(focusToken: started, fitRequest: 0, selectedTTL: nil), .fitRoute)
        // Hop updates with the same trace, fit token and selection keep the zoom.
        XCTAssertEqual(
            camera.event(focusToken: started, fitRequest: 0, selectedTTL: nil), .keep)

        XCTAssertEqual(
            camera.event(focusToken: started, fitRequest: 1, selectedTTL: nil), .fitRoute)
        XCTAssertEqual(
            camera.event(focusToken: started, fitRequest: 1, selectedTTL: 3), .selectHop)
        XCTAssertEqual(
            camera.event(focusToken: started, fitRequest: 1, selectedTTL: 3), .keep)
        XCTAssertEqual(
            camera.event(focusToken: started, fitRequest: 2, selectedTTL: nil), .fitRoute)
    }

    func testOldRoutesLandOnTheirTabs() {
        XCTAssertEqual(TracerouteTabRoute.tab(for: .traceroute), .trace)
        XCTAssertEqual(TracerouteTabRoute.tab(for: .visualTraceroute), .trace)
        XCTAssertEqual(TracerouteTabRoute.tab(for: .mtr), .continuous)
        XCTAssertEqual(TracerouteTabRoute.trace.tool, .visualTraceroute)
        XCTAssertEqual(TracerouteTabRoute.continuous.tool, .mtr)
    }

    func testTracerouteMTRAndBackForwardKeepTheTabRoute() {
        var history = ToolHistory(.traceroute)
        history.visit(.visualTraceroute)
        history.visit(.mtr)
        history.goBack()
        XCTAssertEqual(history.current.tool, .visualTraceroute)
        history.goForward()
        XCTAssertEqual(history.current.tool, .mtr)
        XCTAssertEqual(TracerouteTabRoute.tab(for: history.current.tool), .continuous)
    }

    func testCopyReadsOnlyTheActiveTab() {
        let visual = "LanFi traceroute target.example\n1\t203.0.113.1"
        let mtr = "LanFi MTR target.example · 3 rounds\n\n1\t203.0.113.1"

        XCTAssertEqual(
            TracerouteTabsState.copyText(for: .trace, visual: visual, mtr: mtr), visual)
        XCTAssertEqual(
            TracerouteTabsState.copyText(for: .continuous, visual: visual, mtr: mtr), mtr)
        XCTAssertNil(TracerouteTabsState.copyText(for: .continuous, visual: visual, mtr: nil))
        XCTAssertTrue(
            TracerouteTabsState.canCopy(
                for: .trace, visualHasResult: true, mtrHasReport: false))
        XCTAssertFalse(
            TracerouteTabsState.canCopy(
                for: .continuous, visualHasResult: true, mtrHasReport: false))
    }

    func testHostFollowsTheTabUntilThatTabHasItsOwnResult() {
        XCTAssertEqual(
            TracerouteTabsState.hostForMTR(
                visualHost: "example.com", mtrHost: "1.1.1.1", mtrHasResult: false,
                mtrIsRunning: false),
            "example.com")
        XCTAssertEqual(
            TracerouteTabsState.hostForMTR(
                visualHost: "example.com", mtrHost: "1.1.1.1", mtrHasResult: true,
                mtrIsRunning: false),
            "1.1.1.1")
        XCTAssertEqual(
            TracerouteTabsState.hostForTrace(
                visualHost: "example.com", mtrHost: "9.9.9.9", visualHasResult: false,
                visualIsRunning: false),
            "9.9.9.9")
        XCTAssertEqual(
            TracerouteTabsState.hostForTrace(
                visualHost: "example.com", mtrHost: "9.9.9.9", visualHasResult: true,
                visualIsRunning: false),
            "example.com")
    }
}
