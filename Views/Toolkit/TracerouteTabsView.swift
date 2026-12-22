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

    enum Tab: String, CaseIterable, Identifiable {
        case trace
        case continuous

        var id: String { rawValue }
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

    private var tab: Tab { toolkit.selection == .mtr ? .continuous : .trace }

    var body: some View {
        VStack(spacing: 0) {
            ToolkitHeaderBar {
                AppTabBar(
                    items: Tab.allCases.map {
                        .init(id: $0.rawValue, title: $0.title, icon: $0.icon)
                    },
                    selection: Binding(
                        get: { tab.rawValue },
                        set: { toolkit.select($0 == Tab.continuous.rawValue ? .mtr : .visualTraceroute) }))
            } trailing: {
                Text(tab == .trace ? visual.host : mtr.host)
                    .font(.caption2.monospaced())
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }

            switch tab {
            case .trace:
                VisualTracerouteToolView(model: visual)
            case .continuous:
                MTRToolView(model: mtr)
            }
        }
        .onChange(of: visual.host) { value in
            if !value.isEmpty, mtr.host.isEmpty { mtr.host = value }
        }
    }
}
