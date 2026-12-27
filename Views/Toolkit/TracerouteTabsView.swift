import SwiftUI

/// One Traceroute screen with a second tab for MTR.
///
/// The classic trace, the map and the sortable hop table were already one view;
/// MTR is the same question asked repeatedly (per-hop loss and jitter over
/// time), so it sits behind the same target field instead of a second sidebar
/// entry. A deep link to `mtr` still lands here, on the MTR tab. Continuous
/// monitoring itself lives in the single shared Route Monitor.
struct TracerouteTabsView: View {
    @ObservedObject var visual: VisualTracerouteToolModel
    @ObservedObject var mtr: MTRToolModel
    @ObservedObject var toolkit: ToolkitViewModel

    private var tab: TracerouteTabRoute {
        TracerouteTabRoute.tab(for: toolkit.selection)
    }

    var body: some View {
        VStack(spacing: 0) {
            ToolkitHeaderBar {
                AppTabBar(
                    items: TracerouteTabRoute.allCases.map {
                        .init(id: $0.rawValue, title: $0.title, icon: $0.icon)
                    },
                    selection: Binding(
                        get: { tab.rawValue },
                        set: { value in
                            guard let route = TracerouteTabRoute(rawValue: value) else { return }
                            toolkit.select(route.tool)
                        }))
            } trailing: {
                HStack(spacing: DesignToken.Spacing.compact) {
                    Text(tab == .trace ? visual.routeHost : mtr.host)
                        .font(.caption2.monospaced())
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                    AppIconButton(
                        systemImage: "doc.on.doc",
                        label: "Copy the active result as text",
                        tint: .secondary
                    ) {
                        copyActiveResult()
                    }
                    .disabled(!canCopy)
                }
            }

            switch tab {
            case .trace:
                VisualTracerouteToolView(model: visual)
            case .continuous:
                MTRToolView(model: mtr)
            }
        }
        .onChange(of: tab) { newTab in
            switch newTab {
            case .continuous:
                mtr.host = TracerouteTabsState.hostForMTR(
                    visualHost: visual.host, mtrHost: mtr.host,
                    mtrHasResult: mtr.report != nil, mtrIsRunning: mtr.isRunning)
            case .trace:
                visual.host = TracerouteTabsState.hostForTrace(
                    visualHost: visual.host, mtrHost: mtr.host,
                    visualHasResult: !visual.hops.isEmpty || visual.startedAt != nil,
                    visualIsRunning: visual.isRunning)
            }
        }
        .onChange(of: visual.host) { value in
            guard tab == .continuous, !value.isEmpty, mtr.report == nil, !mtr.isRunning
            else { return }
            mtr.host = value
        }
    }

    private var canCopy: Bool {
        TracerouteTabsState.canCopy(
            for: tab, visualHasResult: !visual.hops.isEmpty, mtrHasReport: mtr.report != nil)
    }

    private func copyActiveResult() {
        guard
            let text = TracerouteTabsState.copyText(
                for: tab, visual: visual.copyText, mtr: mtr.copyText)
        else { return }
        Clipboard.copy(text)
    }
}

private extension TracerouteTabRoute {
    var title: LocalizedStringKey {
        switch self {
        case .trace: return "Route"
        case .continuous: return "MTR"
        }
    }
    var icon: String {
        switch self {
        case .trace: return "point.3.connected.trianglepath.dotted"
        case .continuous: return "chart.line.uptrend.xyaxis"
        }
    }
}
