import XCTest
import LanFiCore

/// The registry is the single routing table: a tool points at one `ToolScreen`,
/// and the MCP specs it exposes are named on the same descriptor.
final class ToolRoutingTests: XCTestCase {
    func testNavigationRestoresTabsAndBranchesOnlyForNewDestinations() {
        var history = ToolHistory(.dnsPropagation)
        history.goBack()
        history.visit(.visualTraceroute)
        history.visit(.mtr)
        history.goBack()
        XCTAssertEqual(history.current.tool, .visualTraceroute)
        history.visit(.visualTraceroute)
        history.goForward()
        XCTAssertEqual(history.current.tool, .mtr)
        history.goBack()
        history.goBack()
        XCTAssertEqual(history.current.tool, .dnsPropagation)
        history.visit(.ping)
        history.goForward()
        XCTAssertEqual(history.current.tool, .ping)
        XCTAssertEqual(history.back, [ToolVisit(tool: .dnsPropagation)])
    }

    func testConnectionTabsRestoreExactDestination() {
        var history = ToolHistory(.openConnections)
        history.visit(.openConnections, subroute: "rules")
        history.visit(.processTraffic)
        XCTAssertEqual(history.current.connectionsTab, "traffic")
        history.goBack()
        XCTAssertEqual(history.current.connectionsTab, "rules")
        history.goBack()
        XCTAssertEqual(history.current.connectionsTab, "sockets")
        history.goForward()
        XCTAssertEqual(history.current.connectionsTab, "rules")
    }

    func testEveryToolHasARoute() {
        for tool in ToolboxTool.allCases {
            XCTAssertFalse(tool.screen.rawValue.isEmpty, "No route for \(tool.rawValue)")
        }
    }

    func testTabbedToolsShareTheConnectionsScreen() {
        XCTAssertEqual(ToolboxTool.openConnections.screen, .connections)
        XCTAssertEqual(ToolboxTool.processTraffic.screen, .connections)
        XCTAssertFalse(ToolboxTool.processTraffic.showsInSidebar)
        XCTAssertTrue(ToolboxTool.openConnections.showsInSidebar)
    }

    /// Selecting a tab (Traffic, GeoIP, Path Check) must keep its host's
    /// sidebar row highlighted instead of leaving the sidebar blank.
    func testTabsKeepTheirHostInTheSidebar() {
        XCTAssertEqual(ToolboxTool.processTraffic.sidebarHost, .openConnections)
        XCTAssertEqual(ToolboxTool.geoIP.sidebarHost, .whois)
        XCTAssertEqual(ToolboxTool.pathCheck.sidebarHost, .portScan)
        XCTAssertEqual(ToolboxTool.traceroute.sidebarHost, .visualTraceroute)
        XCTAssertEqual(ToolboxTool.mtr.sidebarHost, .visualTraceroute)
        XCTAssertEqual(ToolboxTool.dnsPropagation.sidebarHost, .dnsLookup)
        for tool in ToolboxTool.allCases where tool.showsInSidebar {
            XCTAssertEqual(tool.sidebarHost, tool)
        }
    }

    func testEveryScreenIsReachable() {
        // Every screen in the enum is reachable from at least one tool; the
        // merged screens (.visualTraceroute, .whoisGeoIP) are routes other
        // tools share rather than separate destinations.
        let routed = Set(ToolboxTool.allCases.map(\.screen))
        XCTAssertEqual(routed.count, ToolScreen.allCases.count)
        for screen in ToolScreen.allCases {
            XCTAssertTrue(routed.contains(screen), "No tool routes to \(screen.rawValue)")
        }
    }

    func testClassicTracerouteIsMergedIntoTheVisualScreen() {
        XCTAssertEqual(ToolboxTool.traceroute.screen, .visualTraceroute)
        XCTAssertFalse(ToolboxTool.traceroute.showsInSidebar)
        XCTAssertTrue(ToolboxTool.visualTraceroute.showsInSidebar)
    }

    func testMTRIsTheContinuousTabOfTraceroute() {
        XCTAssertEqual(ToolboxTool.mtr.screen, .visualTraceroute)
        XCTAssertFalse(ToolboxTool.mtr.showsInSidebar)
        XCTAssertTrue(ToolboxTool.visualTraceroute.showsInSidebar)
    }

    func testWhoisAndGeoIPShareOneScreen() {
        XCTAssertEqual(ToolboxTool.whois.screen, .whoisGeoIP)
        XCTAssertEqual(ToolboxTool.geoIP.screen, .whoisGeoIP)
        XCTAssertTrue(ToolboxTool.whois.showsInSidebar)
        XCTAssertFalse(ToolboxTool.geoIP.showsInSidebar)
    }

    func testPathCheckIsAShortPortScan() {
        XCTAssertEqual(ToolboxTool.pathCheck.screen, .portScan)
        XCTAssertFalse(ToolboxTool.pathCheck.showsInSidebar)
        XCTAssertTrue(ToolboxTool.portScan.showsInSidebar)
    }

    func testSidebarToolsHaveDistinctScreensOrASharedHost() {
        var seen: [ToolScreen: ToolboxTool] = [:]
        for tool in ToolboxTool.allCases where tool.showsInSidebar {
            if let existing = seen[tool.screen] {
                XCTFail(
                    "\(tool.rawValue) and \(existing.rawValue) both show \(tool.screen.rawValue) in the sidebar"
                )
            }
            seen[tool.screen] = tool
        }
    }

    func testDescriptorMCPToolsExistInTheRegistry() {
        let names = Set(MCPToolRegistry.names)
        for tool in ToolboxTool.allCases {
            for name in tool.mcpTools {
                XCTAssertTrue(names.contains(name), "\(tool.rawValue) lists unknown MCP tool \(name)")
            }
        }
    }

    func testMCPRegistryIsWellFormed() {
        let specs = MCPToolRegistry.all
        XCTAssertEqual(Set(specs.map(\.name)).count, specs.count)
        XCTAssertEqual(MCPToolkit.definitions.count, specs.count)
        for spec in specs {
            let definition = spec.definition
            XCTAssertEqual(definition["name"] as? String, spec.name)
            XCTAssertNotNil(definition["description"] as? String)
            let schema = definition["inputSchema"] as? [String: Any]
            XCTAssertEqual(schema?["type"] as? String, "object")
            XCTAssertNotNil(schema?["properties"] as? [String: Any])
            XCTAssertEqual(schema?["additionalProperties"] as? Bool, false, spec.name)
            let annotations = definition["annotations"] as? [String: Any]
            XCTAssertNotNil(annotations?["readOnlyHint"] as? Bool, spec.name)
            XCTAssertNotNil(annotations?["destructiveHint"] as? Bool, spec.name)
            XCTAssertNotNil(annotations?["idempotentHint"] as? Bool, spec.name)
            XCTAssertNotNil(annotations?["openWorldHint"] as? Bool, spec.name)
        }
    }

    func testMCPAnnotationsMatchToolEffects() throws {
        func annotations(_ name: String) throws -> [String: Bool] {
            let spec = try XCTUnwrap(MCPToolRegistry.all.first { $0.name == name })
            return try XCTUnwrap(spec.definition["annotations"] as? [String: Bool])
        }
        let local = try annotations("lanfi_dhcp_dns")
        XCTAssertEqual(local["readOnlyHint"], true)
        XCTAssertEqual(local["openWorldHint"], false)
        let probe = try annotations("lanfi_bonjour_services")
        XCTAssertEqual(probe["readOnlyHint"], true)
        XCTAssertEqual(probe["openWorldHint"], true)
        let live = try annotations("lanfi_start_capture")
        XCTAssertEqual(live["readOnlyHint"], false)
        XCTAssertEqual(live["idempotentHint"], false)
        XCTAssertEqual(live["destructiveHint"], false)
    }

    func testEveryHandlerNameIsAdvertised() {
        // The handler switch is the other half of the contract: every name it
        // answers must be in the registry, otherwise it is invisible to clients.
        let names = Set(MCPToolRegistry.names)
        XCTAssertTrue(names.contains("lanfi_scan_summary"))
        XCTAssertTrue(names.contains("lanfi_open_connections"))
        XCTAssertTrue(names.contains("lanfi_diagnostics"))
        XCTAssertTrue(names.contains("lanfi_decoded_fields"))
        XCTAssertTrue(names.contains("lanfi_topology"))
        XCTAssertTrue(names.contains("lanfi_isolation"))
        XCTAssertTrue(names.contains("lanfi_report"))
        XCTAssertTrue(names.contains("lanfi_captive_portal"))
        XCTAssertTrue(names.contains("lanfi_tls_interception"))
        XCTAssertTrue(names.contains("lanfi_dhcp_dns"))
        XCTAssertTrue(names.contains("lanfi_ipv6_reality"))
        XCTAssertTrue(names.contains("lanfi_proxy_audit"))
        XCTAssertTrue(names.contains("lanfi_router_services"))
        XCTAssertTrue(names.contains("lanfi_bonjour_services"))
        XCTAssertTrue(names.contains("lanfi_tcpip_stack"))
        XCTAssertTrue(names.contains("lanfi_neighbors"))
        XCTAssertTrue(names.contains("lanfi_dhcp_policy"))
        XCTAssertEqual(names.count, 47)
    }
}
