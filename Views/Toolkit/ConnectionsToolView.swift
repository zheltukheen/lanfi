import SwiftUI

/// One screen for "what is using this Mac's network": the read-only TCP socket
/// list, the opt-in per-process rates and the local block rules. They answer the
/// same question from three sides — which process, on which endpoint, moving how
/// much — so they share one sidebar entry and a tab strip instead of separate
/// near-identical tools.
struct ConnectionsToolView: View {
    @ObservedObject var toolkit: ToolkitViewModel
    private var tab: String { toolkit.history.current.connectionsTab }

    private var selection: Binding<String> {
        Binding(
            get: { tab },
            set: { id in
                if id == "traffic" {
                    toolkit.select(.processTraffic)
                } else {
                    toolkit.select(.openConnections, subroute: id == "rules" ? "rules" : nil)
                }
            })
    }

    var body: some View {
        VStack(spacing: 0) {
            ToolkitHeaderBar {
                AppTabBar(
                    items: [
                        .init(id: "sockets", title: "Sockets", icon: "arrow.triangle.branch"),
                        .init(
                            id: "traffic", title: "Traffic",
                            icon: "arrow.up.arrow.down.circle"),
                        .init(id: "rules", title: "Rules", icon: "shield.lefthalf.filled"),
                    ],
                    selection: selection
                )
            }

            Group {
                switch tab {
                case "traffic":
                    ProcessTrafficToolView(rules: toolkit.connectionRules)
                case "rules":
                    ConnectionRulesView(rules: toolkit.connectionRules)
                default:
                    OpenConnectionsToolView(rules: toolkit.connectionRules)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}
