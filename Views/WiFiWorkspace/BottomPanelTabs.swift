import SwiftUI

struct BottomPanelTabs: View {
    @Binding var selectedTab: Int

    var body: some View {
        AppTabBar(
            items: WiFiPanel.displayOrder.map { panel in
                .init(
                    id: String(panel.rawValue), title: LocalizedStringKey(panel.title),
                    icon: panel.icon)
            },
            selection: Binding(
                get: { String(selectedTab) },
                set: { selectedTab = Int($0) ?? selectedTab }
            )
        )
        .frame(maxWidth: .infinity)
        .padding(.horizontal, Theme.Spacing.small)
        .padding(.vertical, Theme.Spacing.tight)
        .background(Material.bar)
    }
}
