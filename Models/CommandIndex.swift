import Foundation

/// Raw values are stored in existing window layouts and used by deep links.
enum WiFiPanel: Int, CaseIterable {
    case overview = 0, profile = 1, rawData = 3, allBands = 9
    case spectrum = 4, history = 5, monitor = 8, capture = 7

    static let displayOrder: [WiFiPanel] = [
        .overview, .allBands, .spectrum, .history, .monitor, .profile, .rawData, .capture,
    ]

    var title: String {
        switch self {
        case .overview: return String(localized: "Overview")
        case .profile: return String(localized: "Profile")
        case .rawData: return String(localized: "Raw Data")
        case .allBands: return String(localized: "All Bands")
        case .spectrum: return String(localized: "Spectrum")
        case .history: return String(localized: "History")
        case .monitor: return String(localized: "Monitor")
        case .capture: return String(localized: "Capture")
        }
    }

    var icon: String {
        switch self {
        case .overview: return "sparkles"
        case .profile: return "square.stack.3d.up"
        case .rawData: return "list.bullet.rectangle"
        case .allBands: return "rectangle.split.3x1"
        case .spectrum: return "waveform.path.ecg"
        case .history: return "clock.arrow.circlepath"
        case .monitor: return "waveform.path.ecg.rectangle"
        case .capture: return "record.circle"
        }
    }
}

/// Where a command palette entry takes the user.
enum CommandDestination: Equatable {
    case tool(ToolboxTool)
    case settings(SettingsSection)
    /// A panel of the Wi-Fi workspace, addressed by its bottom-tab index.
    case wifiTab(Int)
}

/// One indexed action behind ⌘K.
struct CommandItem: Identifiable, Equatable {
    let id: String
    let title: String
    /// A short line under the title; empty when the title says everything.
    let subtitle: String
    let category: String
    /// Extra words a user might type instead of the title.
    let keywords: [String]
    let destination: CommandDestination
}

/// The palette's searchable index.
///
/// The index is declarative: every sidebar tool, every settings page and every
/// Wi-Fi workspace panel is registered here once, so a new screen shows up in
/// ⌘K without touching the palette view. Ranking is deliberately simple and
/// unit-tested: an exact title beats a title prefix, which beats a title
/// substring, then a keyword, then the subtitle and finally the category.
enum CommandIndex {
    static let all: [CommandItem] = toolItems + settingsItems + workspaceItems

    /// Ranked matches, best first. An empty query returns nothing: the palette
    /// lists destinations only once the user starts typing.
    static func results(for query: String, limit: Int = 12) -> [CommandItem] {
        Array(matches(in: all, query: query).prefix(max(0, limit)))
    }

    static func tools(for query: String) -> [ToolboxTool] {
        matches(in: toolItems, query: query).compactMap {
            guard case .tool(let tool) = $0.destination else { return nil }
            return tool
        }
    }

    private static func matches(in items: [CommandItem], query: String) -> [CommandItem] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        return items.compactMap { item -> (item: CommandItem, score: Int)? in
            if case .tool(let tool) = item.destination,
                let tab = searchableTabs.first(where: {
                    $0.sidebarHost == tool && $0.title.localizedCaseInsensitiveContains(trimmed)
                        && ($0.title.localizedCaseInsensitiveCompare(trimmed) == .orderedSame || trimmed.count >= 3)
                        && !tool.title.localizedCaseInsensitiveContains(trimmed)
                })
            {
                let match = toolItem(tab)
                return (match, rank(match, query: trimmed) ?? 3)
            }
            guard let score = rank(item, query: trimmed) else { return nil }
            return (item, score)
        }
        .sorted { lhs, rhs in
            if lhs.score != rhs.score { return lhs.score < rhs.score }
            if lhs.item.title.count != rhs.item.title.count {
                return lhs.item.title.count < rhs.item.title.count
            }
            return lhs.item.title.localizedStandardCompare(rhs.item.title) == .orderedAscending
        }
        .map(\.item)
    }

    /// A lower score is a better match; nil means the item does not match.
    static func rank(_ item: CommandItem, query: String) -> Int? {
        let needle = query.lowercased()
        let title = item.title.lowercased()
        if title == needle { return 0 }
        if title.hasPrefix(needle) { return 1 }
        if title.contains(needle) { return 2 }
        if item.keywords.contains(where: { $0.lowercased().contains(needle) }) { return 3 }
        if item.subtitle.lowercased().contains(needle) { return 4 }
        if item.category.lowercased().contains(needle) { return 5 }
        return nil
    }

    // MARK: - Entries

    private static let searchableTabs: [ToolboxTool] = [.mtr, .dnsPropagation, .processTraffic]

    private static let toolItems: [CommandItem] =
        ToolboxTool.allCases.filter { $0.isAvailable && $0.showsInSidebar }.map(toolItem)

    private static func toolItem(_ tool: ToolboxTool) -> CommandItem {
        CommandItem(
            id: "tool.\(tool.rawValue)",
            title: tool.title,
            subtitle: tool.plannedDetail,
            category: tool.section.title,
            keywords: tool.mcpTools
                + ToolboxTool.allCases.filter { !$0.showsInSidebar && $0.sidebarHost == tool }.map(\.title),
            destination: .tool(tool))
    }

    private static var settingsItems: [CommandItem] {
        SettingsSection.allCases.map { section in
            CommandItem(
                id: "settings.\(section.rawValue)",
                title: section.title,
                subtitle: String(localized: "Settings"),
                category: String(localized: "Settings"),
                keywords: keywords(for: section),
                destination: .settings(section))
        }
    }

    /// Panels of the Wi-Fi workspace, with the bottom-tab index each one uses.
    private static var workspaceItems: [CommandItem] {
        WiFiPanel.displayOrder.map { panel in
            CommandItem(
                id: "workspace.\(panel.rawValue)",
                title: panel.title,
                subtitle: String(localized: "Wi-Fi workspace"),
                category: String(localized: "Wi-Fi workspace"),
                keywords: panel == .overview ? [String(localized: "Insights")] : [],
                destination: .wifiTab(panel.rawValue))
        }
    }

    /// Words that are not in a page's title but describe what it holds, so
    /// "anonymous statistics" finds Privacy and "resolver benchmark" finds
    /// Diagnostics.
    ///
    /// Each page's words are one localized, comma-separated string, so a
    /// Russian user can type «анонимная статистика» and a German user
    /// «anonyme Statistik». The English list is the fallback value in code, so
    /// a missing translation never leaves a page unfindable.
    static func keywords(for section: SettingsSection) -> [String] {
        keywordText(for: section)
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    private static func keywordText(for section: SettingsSection) -> String {
        switch section {
        case .general:
            return String(
                localized: "settings.keywords.general",
                defaultValue: "appearance, density, language, updates, launch at login")
        case .alerts:
            return String(
                localized: "settings.keywords.alerts",
                defaultValue: "notifications, threshold, quiet hours")
        case .wifi:
            return String(
                localized: "settings.keywords.wifi",
                defaultValue: "scan interval, interface, location, rssi")
        case .vendors:
            return String(
                localized: "settings.keywords.vendors",
                defaultValue: "oui, vendor database, manufacturer, oui update")
        case .colors:
            return String(
                localized: "settings.keywords.colors",
                defaultValue: "colour rules, tint, palette")
        case .columns:
            return String(
                localized: "settings.keywords.columns",
                defaultValue: "expression columns, custom columns, table columns")
        case .diagnostics:
            return String(
                localized: "settings.keywords.diagnostics",
                defaultValue: "resolver benchmark, dns benchmark, export bundle")
        case .hardware:
            return String(
                localized: "settings.keywords.hardware",
                defaultValue: "spectrum, external adapter, radio")
        case .automation:
            return String(
                localized: "settings.keywords.automation",
                defaultValue: "shortcuts, url scheme, intents, deep link")
        case .controllers:
            return String(
                localized: "settings.keywords.controllers",
                defaultValue: "unifi, access points, wireless controller")
        case .mcp:
            return String(
                localized: "settings.keywords.mcp",
                defaultValue: "mcp server, agents, automation api")
        case .privacy:
            return String(
                localized: "settings.keywords.privacy",
                defaultValue: "anonymous statistics, telemetry, crash reports, redaction")
        case .toolkit:
            return String(
                localized: "settings.keywords.toolkit",
                defaultValue: "default target, analysis target, toolkit settings")
        case .openSource:
            return String(
                localized: "settings.keywords.openSource",
                defaultValue: "licences, licenses, third party, attribution, sparkle, wireless-regdb")
        }
    }
}
