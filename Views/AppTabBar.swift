import SwiftUI

/// One tab strip for the whole app. Screens pass items and
/// get the same type scale, spacing, selection colour and accessibility traits
/// instead of rebuilding a segmented picker each time.
struct AppTabBar: View {
    struct Item: Identifiable {
        let id: String
        let title: LocalizedStringKey
        let icon: String
    }

    let items: [Item]
    @Binding var selection: String

    var body: some View {
        ViewThatFits(in: .horizontal) {
            strip(showIcons: true).fixedSize()
            strip(showIcons: false).fixedSize()
            Picker("Tabs", selection: $selection) {
                ForEach(items) { item in
                    Label(item.title, systemImage: item.icon).tag(item.id)
                }
            }
            .labelsHidden()
            .fixedSize()
        }
    }

    private func strip(showIcons: Bool) -> some View {
        HStack(spacing: Theme.Spacing.hairline) {
            ForEach(items) { item in
                tab(item, showIcon: showIcons)
            }
        }
    }

    private func tab(_ item: Item, showIcon: Bool) -> some View {
        let isSelected = selection == item.id
        return Button {
            selection = item.id
        } label: {
            HStack(spacing: DesignToken.Spacing.micro) {
                if showIcon { Image(systemName: item.icon) }
                Text(item.title)
                    .lineLimit(1)
            }
            .font(isSelected ? Theme.Typography.tabItemSelected : Theme.Typography.tabItem)
            .foregroundColor(isSelected ? .accentColor : .primary)
            .padding(.horizontal, showIcon ? Theme.Spacing.compact : Theme.Spacing.small)
            .padding(.vertical, DesignToken.Spacing.tight)
            .frame(minHeight: Theme.Toolbar.height)
            .background(
                isSelected ? Theme.Surface.selectionFill : Color.clear,
                in: RoundedRectangle(cornerRadius: Theme.Radius.control)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(item.title)
        .accessibilityLabel(Text(item.title))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
