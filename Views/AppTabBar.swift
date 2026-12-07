import SwiftUI

/// One tab strip for the whole app. Screens that need tabs pass sections and
/// get the same type scale, spacing, selection colour and accessibility traits
/// instead of rebuilding a segmented picker each time.
struct AppTabBar: View {
    struct Item: Identifiable {
        let id: String
        let title: LocalizedStringKey
        let icon: String
    }

    struct Section: Identifiable {
        let id: String
        let title: LocalizedStringKey?
        let items: [Item]
    }

    let sections: [Section]
    @Binding var selection: String
    var showsGroupTitles = true

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(Array(sections.enumerated()), id: \.element.id) { index, section in
                if index > 0 {
                    Divider()
                        .frame(height: 30)
                        .padding(.horizontal, DesignToken.Spacing.small)
                        .padding(.bottom, DesignToken.Spacing.hairline)
                }
                VStack(spacing: DesignToken.Spacing.hairline) {
                    if showsGroupTitles, let title = section.title {
                        Text(title)
                            .font(Theme.Typography.micro)
                            .tracking(Theme.Tracking.badge)
                            .foregroundColor(.secondary)
                    }
                    HStack(spacing: 0) {
                        ForEach(section.items) { item in
                            tab(item)
                        }
                    }
                }
                .padding(.horizontal, DesignToken.Spacing.tight)
            }
        }
    }

    private func tab(_ item: Item) -> some View {
        let isSelected = selection == item.id
        return Button {
            selection = item.id
        } label: {
            HStack(spacing: DesignToken.Spacing.micro) {
                Image(systemName: item.icon)
                Text(item.title)
                    .lineLimit(1)
            }
            .font(isSelected ? Theme.Typography.tabItemSelected : Theme.Typography.tabItem)
            .foregroundColor(isSelected ? .accentColor : .primary)
            .padding(.horizontal, DesignToken.Spacing.medium)
            .padding(.vertical, DesignToken.Spacing.tight)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help(item.title)
        .accessibilityLabel(Text(item.title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
