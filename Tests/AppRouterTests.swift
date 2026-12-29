import XCTest

@MainActor
final class AppRouterTests: XCTestCase {
    func testPendingDestinationIsDeliveredOnceAndLatestWins() {
        let router = AppRouter()
        router.request(.tool(.uptimeMonitor))
        router.request(.tool(.routeMonitor))
        XCTAssertEqual(router.pending, .tool(.routeMonitor))
        XCTAssertEqual(router.takePending(), .tool(.routeMonitor))
        XCTAssertNil(router.pending)
        XCTAssertNil(router.takePending())
    }

    func testRequestsBeforeMountAreKept() {
        let router = AppRouter()
        router.request(.wifiPanel(WiFiPanel.capture.rawValue))
        // No view has consumed it yet, so the route waits for the first mount.
        XCTAssertEqual(router.pending, .wifiPanel(WiFiPanel.capture.rawValue))
        XCTAssertEqual(router.takePending(), .wifiPanel(WiFiPanel.capture.rawValue))
    }

    func testOpenRequestsAndCallsRegisteredWindowHandler() {
        let router = AppRouter()
        var opened = 0
        router.registerOpenHandler { opened += 1 }
        router.open(.tool(.ping))
        XCTAssertEqual(opened, 1)
        XCTAssertEqual(router.pending, .tool(.ping))
    }

    func testUnavailableToolFallsBackToASafeAvailableScreen() {
        let resolved = AppDestination.tool(.overview).resolved()
        XCTAssertEqual(resolved, .tool(.overview))
        for tool in ToolboxTool.allCases {
            let destination = AppDestination.tool(tool, subroute: "tab").resolved()
            guard case .tool(let target, _) = destination else {
                XCTFail("Tool route did not resolve to a tool")
                return
            }
            XCTAssertTrue(target.isAvailable, "\(tool.rawValue) resolved to unavailable \(target.rawValue)")
        }
    }

    func testRetiredPanelFallsBackToOverview() {
        XCTAssertEqual(
            AppDestination.wifiPanel(999).resolved(),
            .wifiPanel(WiFiPanel.overview.rawValue))
        XCTAssertEqual(
            AppDestination.wifiPanel(WiFiPanel.history.rawValue).resolved(),
            .wifiPanel(WiFiPanel.history.rawValue))
    }

    func testDeepLinkMappingUsesOneRouterDestination() {
        XCTAssertEqual(
            AppRouter.destination(for: .tab(1)), .wifiPanel(1))
        XCTAssertEqual(
            AppRouter.destination(for: .tab(2)), .tool(.networkMonitor))
        XCTAssertEqual(
            AppRouter.destination(for: .tab(6)), .tool(.internetCheck))
        XCTAssertEqual(
            AppRouter.destination(for: .interfaces), .tool(.networkMonitor))
        XCTAssertEqual(
            AppRouter.destination(for: .search("AX55")), .search("AX55"))
        XCTAssertEqual(
            AppRouter.destination(for: .runDiagnostics), .runDiagnostics)
        XCTAssertEqual(
            AppRouter.destination(for: .toolkit(.uptimeMonitor)),
            .tool(.uptimeMonitor, subroute: nil))
        XCTAssertEqual(
            AppRouter.destination(for: .device("LF-1A2B")), .device("LF-1A2B"))
    }

    func testRoamingSessionKeepsWalkAndProbeAcrossScreens() {
        let session = RoamingTestSession(probe: RoamPingProbe())
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        session.startWalk(at: start)
        XCTAssertEqual(session.walkStart, start)
        // Leaving and returning to the tool reads the same app-level owner.
        XCTAssertTrue(RoamingTestSession.shared === RoamingTestSession.shared)
        let id = session.walkID
        session.startWalk(at: start.addingTimeInterval(1))
        XCTAssertEqual(session.walkID, id)
        XCTAssertEqual(session.walkStart, start)
        session.finish(samples: [], events: [], connected: nil, visible: [], at: start.addingTimeInterval(5))
        XCTAssertFalse(session.walking)
        XCTAssertEqual(session.window([start, start.addingTimeInterval(6)], at: \.self), [start])
        session.useAllHistory()
        XCTAssertNil(session.walkStart)
        session.stopProbe()
        XCTAssertFalse(session.isProbing)
    }

    func testToolConsoleStoreKeepsStatePerTool() {
        let store = ToolConsoleStore()
        let first = store.model(for: "wdutil")
        first.arguments = "info --verbose"
        let again = store.model(for: "wdutil")
        XCTAssertTrue(first === again)
        XCTAssertEqual(again.arguments, "info --verbose")

        let other = store.model(for: "blueutil")
        XCTAssertFalse(first === other)
        XCTAssertEqual(other.toolID, "blueutil")
    }

    func testToolConsoleModelParsesQuotedArguments() {
        XCTAssertEqual(
            ToolConsoleModel.parseArguments("iw phy \"My AP\" --flag"),
            ["iw", "phy", "My AP", "--flag"])
        XCTAssertEqual(ToolConsoleModel.parseArguments("   "), [])
    }

    func testMCPLiveActionServiceStartsOnePoller() {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LanFi-mcp-live-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let service = MCPLiveActionService(directory: directory)
        service.start()
        service.start()
        XCTAssertTrue(service.isRunning)
        service.stop()
        XCTAssertFalse(service.isRunning)
    }
}
