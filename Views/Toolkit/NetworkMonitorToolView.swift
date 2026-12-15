import AppKit
import SwiftUI
import LanFiCore

struct NetworkMonitorToolView: View {
    @ObservedObject var interfaces: InterfacesViewModel
    @StateObject private var accounting = TrafficAccounting.shared
    @State private var tab: NetworkMonitorTab =
        ProcessInfo.processInfo.arguments.contains("--routes") ? .routes : .overview
    @State private var routes: [NetworkRoute] = []
    @State private var routesLoaded = false
    @State private var routeChangeLog = RouteTableChangeLog()
    @State private var isLoadingRoutes = false
    @State private var routesError: String?

    var body: some View {
        VStack(spacing: 0) {
            ToolkitHeaderBar {
                AppTabBar(
                    sections: [
                        .init(
                            id: "monitor", title: nil,
                            items: [
                                .init(
                                    id: NetworkMonitorTab.overview.rawValue,
                                    title: "Overview", icon: "gauge"),
                                .init(
                                    id: NetworkMonitorTab.routes.rawValue,
                                    title: "Routes", icon: "arrow.triangle.branch"),
                            ])
                    ],
                    selection: tabSelection,
                    showsGroupTitles: false)
            } trailing: {
                if tab == .routes {
                    AppButton(
                        "Refresh", systemImage: "arrow.clockwise", isBusy: isLoadingRoutes
                    ) {
                        Task { await loadRoutes() }
                    }
                }
            }

            switch tab {
            case .overview:
                VStack(spacing: 0) {
                    usageCard
                        .padding(.horizontal, DesignToken.Spacing.card)
                        .padding(.top, DesignToken.Spacing.medium)
                    InterfacesView(interfaces: interfaces)
                }
            case .routes:
                routesContent
            }
        }
        .task(id: tab) {
            if interfaces.report.interfaces.isEmpty {
                await interfaces.refresh()
            }
            if tab == .routes, !routesLoaded { await loadRoutes() }
        }
    }

    private var routesContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                if let routesError {
                    ToolkitErrorBanner(message: routesError)
                }
                if !routes.isEmpty {
                    summary
                    routesTable
                    if !routeChangeLog.entries.isEmpty {
                        routeChangesCard
                    }
                } else if !isLoadingRoutes {
                    ToolkitEmptyState(
                        icon: "arrow.triangle.branch",
                        title: "No routes found",
                        message: "The system route table is empty or could not be read."
                    )
                }
            }
            .padding(DesignToken.Spacing.card)
        }
    }

    private var tabSelection: Binding<String> {
        Binding(
            get: { tab.rawValue },
            set: { raw in tab = NetworkMonitorTab(rawValue: raw) ?? .overview })
    }

    /// P2: day/week/month/total volumes from the interface counters, stored
    /// locally next to the other LanFi stores.
    private var usageCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("Data usage")
                    Spacer()
                    AppButton("Export CSV…") { accounting.exportCSV() }
                    AppButton("Reset", tone: .quiet) { accounting.reset() }
                }
                HStack(spacing: DesignToken.Spacing.section) {
                    ForEach(TrafficRange.allCases) { range in
                        ToolkitMetric(
                            title: LocalizedStringKey(range.title),
                            value: TrafficByteFormat.string(accounting.volume(range).total))
                    }
                    Spacer()
                }
                Text(
                    "Counted from the interface byte counters once a minute; the ledger stays on this Mac."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
            }
        }
    }

    private var summary: some View {
        ToolkitCard {
            HStack(spacing: DesignToken.Spacing.sheet) {
                ToolkitMetric(title: "Routes", value: "\(routes.count)")
                ToolkitMetric(
                    title: "Default route",
                    value: defaultRoute?.gateway ?? "—")
                ToolkitMetric(
                    title: "Primary interface",
                    value: interfaces.report.primaryInterface ?? "—")
                Spacer()
            }
        }
    }

    private var defaultRoute: NetworkRoute? {
        let defaults = routes.filter(\.isDefault)
        if let primary = interfaces.report.primaryInterface,
            let matching = defaults.first(where: { $0.interface == primary })
        {
            return matching
        }
        return defaults.first
    }

    private var routeColumns: [AppTableColumn<NetworkRoute>] {
        [
            AppTableColumn(
                id: "destination", title: "Destination", minWidth: 150,
                value: { .text($0.destination) }
            ) { route in
                HStack(spacing: DesignToken.Spacing.tight) {
                    if route.isDefault {
                        Image(systemName: "arrow.turn.down.right")
                            .font(.caption2)
                            .foregroundColor(.accentColor)
                    }
                    Text(route.destination)
                        .font(.caption.monospaced())
                }
            },
            AppTableColumn(
                id: "gateway", title: "Gateway", minWidth: 120,
                value: { .text($0.gateway) }
            ) { route in
                Text(route.gateway)
                    .font(.caption.monospaced())
                    .foregroundColor(.secondary)
            },
            AppTableColumn(
                id: "flags", title: "Flags", minWidth: 70,
                value: { .text($0.flags) }
            ) { route in
                Text(route.flags)
                    .font(.caption.monospaced())
                    .foregroundColor(.secondary)
            },
            AppTableColumn(
                id: "interface", title: "Interface", minWidth: 70,
                value: { .text($0.interface) }
            ) { route in
                Text(route.interface)
                    .font(.caption.monospaced())
            },
            AppTableColumn(
                id: "expire", title: "Expire", minWidth: 70,
                value: { .text($0.expire) }
            ) { route in
                Text(route.expire ?? "—")
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.secondary)
            },
        ]
    }

    private var routesTable: some View {
        ToolkitCard(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    SectionLabel("Routing table")
                    Spacer()
                    Text("IPv4 · netstat -rn -f inet")
                        .font(.caption2.monospaced())
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, DesignToken.Spacing.card)
                .padding(.top, DesignToken.Spacing.medium)
                .padding(.bottom, DesignToken.Spacing.tight)

                AppTable(columns: routeColumns, rows: routes, initialKey: "destination")
                    .frame(height: min(CGFloat(routes.count) * 24 + 44, 540))
            }
        }
    }

    private var routeChangesCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("Route changes")
                    Spacer()
                    Text(String(format: String(localized: "%lld changes"), routeChangeLog.entries.count))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                ForEach(routeChangeLog.entries) { change in
                    HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                        Image(systemName: routeChangeIcon(change.kind))
                            .font(.caption2)
                            .foregroundColor(routeChangeColor(change.kind))
                            .frame(width: DesignToken.Layout.rowIconSlot)
                        Text(verbatim: change.summary)
                            .font(.caption)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: DesignToken.Spacing.small)
                        Text(change.at.formatted(date: .omitted, time: .shortened))
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(.secondary)
                    }
                }
            }
        }
    }

    private func routeChangeIcon(_ kind: RouteTableChange.Kind) -> String {
        switch kind {
        case .added: return "plus.circle.fill"
        case .removed: return "minus.circle.fill"
        case .changed: return "arrow.right.circle.fill"
        }
    }

    private func routeChangeColor(_ kind: RouteTableChange.Kind) -> Color {
        switch kind {
        case .added: return AppPalette.ok
        case .removed: return AppPalette.danger
        case .changed: return AppPalette.warning
        }
    }

    private func loadRoutes() async {
        guard !isLoadingRoutes else { return }
        isLoadingRoutes = true
        routesError = nil
        do {
            let read = try await RouteTableReader().read()
            routes = read
            routeChangeLog.observe(read, at: Date())
            routesLoaded = true
        } catch {
            routesError = error.localizedDescription
        }
        isLoadingRoutes = false
    }
}

private enum NetworkMonitorTab: String, CaseIterable, Identifiable {
    case overview, routes

    var id: String { rawValue }

    var title: String {
        switch self {
        case .overview: return String(localized: "Overview")
        case .routes: return String(localized: "Routes")
        }
    }
}
