import Foundation
import LanFiCore

enum ToolboxSection: String, CaseIterable, Identifiable, Sendable {
    case overview
    case wifi
    case monitoring
    case diagnostics
    case dnsDomains
    case networkTools

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return String(localized: "Overview")
        case .wifi: return String(localized: "Wi-Fi")
        case .diagnostics: return String(localized: "Diagnostics")
        case .dnsDomains: return String(localized: "DNS & Domains")
        case .networkTools: return String(localized: "Network Tools")
        case .monitoring: return String(localized: "Monitoring")
        }
    }
}

enum ToolboxTool: String, CaseIterable, Identifiable, Hashable, Sendable {
    case overview
    case internetCheck
    case ping
    case traceroute
    case mtr
    case visualTraceroute
    case speedTest

    case dnsLookup
    case dnsPropagation
    case whois
    case geoIP
    case sslCertificate
    case wifiCalling

    case portScan
    case pathCheck
    case subnetCalculator
    case iperf3
    case httpTraffic
    case natTest
    case openConnections
    case processTraffic
    case advancedTools

    case networkMonitor
    case uptimeMonitor
    case routeMonitor
    case lanScanner
    case wifiAnalyzer
    case roamingTest
    case knownNetworks
    case securityWatch
    case clientAnalytics
    case siteSurvey
    case gpsMap

    var id: String { rawValue }

    var title: String { ToolRegistry.descriptor(for: self).title }
    var icon: String { ToolRegistry.descriptor(for: self).icon }
    var section: ToolboxSection { ToolRegistry.descriptor(for: self).section }

    /// Tools that are wired in this build. The rest stay visible with a
    /// "Planned" badge so the sidebar keeps Netutilus's information scent
    /// without pretending the screen works.
    var isAvailable: Bool { ToolRegistry.descriptor(for: self).isAvailable }

    var plannedDetail: String { ToolRegistry.descriptor(for: self).plannedDetail }

    /// False for screens that are a tab of a host tool (see `ToolDescriptor`).
    var showsInSidebar: Bool { ToolRegistry.descriptor(for: self).showsInSidebar }

    /// The sidebar entry that owns this screen. Tabs such as Traffic, GeoIP or
    /// Path Check share a screen with their host, so selecting one must keep
    /// the host highlighted instead of blanking the sidebar.
    var sidebarHost: ToolboxTool {
        if showsInSidebar { return self }
        return Self.allCases.first { $0.screen == screen && $0.showsInSidebar } ?? self
    }

    /// The view route this tool draws (shared by tabbed tools).
    var screen: ToolScreen { ToolRegistry.descriptor(for: self).screen }

    /// MCP specs this tool's area exposes.
    var mcpTools: [String] { ToolRegistry.descriptor(for: self).mcpTools }
}

/// A concrete destination, including tabs such as MTR and other subroutes.
/// Only the current destination survives a relaunch.
struct ToolVisit: Hashable, Identifiable, Sendable {
    let id: UUID
    let tool: ToolboxTool
    let subroute: String?

    var connectionsTab: String {
        if tool == .processTraffic { return "traffic" }
        return subroute == "rules" ? "rules" : "sockets"
    }

    init(tool: ToolboxTool, subroute: String? = nil, id: UUID = UUID()) {
        self.id = id
        self.tool = tool
        self.subroute = subroute
    }

    static func == (lhs: ToolVisit, rhs: ToolVisit) -> Bool {
        lhs.tool == rhs.tool && lhs.subroute == rhs.subroute
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(tool)
        hasher.combine(subroute)
    }
}

/// A visit is a concrete destination, including tabs such as MTR. Only the
/// current destination survives a relaunch.
struct ToolHistory {
    private(set) var current: ToolVisit
    private(set) var back: [ToolVisit] = []
    private(set) var forward: [ToolVisit] = []

    init(_ initial: ToolboxTool = .overview) {
        current = ToolVisit(tool: initial)
    }

    mutating func visit(_ tool: ToolboxTool, subroute: String? = nil) {
        guard tool.isAvailable else { return }
        let visit = ToolVisit(tool: tool, subroute: subroute)
        guard visit != current else { return }
        back.append(current)
        if back.count > 100 { back.removeFirst() }
        current = visit
        forward.removeAll()
    }

    mutating func updateSubroute(_ subroute: String?) {
        current = ToolVisit(tool: current.tool, subroute: subroute)
    }

    mutating func goBack() {
        guard let visit = back.popLast() else { return }
        forward.append(current)
        current = visit
    }

    mutating func goForward() {
        guard let visit = forward.popLast() else { return }
        back.append(current)
        current = visit
    }
}
