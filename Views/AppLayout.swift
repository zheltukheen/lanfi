import SwiftUI

/// Shared sheet chrome. Every sheet gets the same padding, alignment and
/// minimum width instead of its own numbers, and large sheets opt into the
/// wide token rather than inventing a width.
private struct AppSheetModifier: ViewModifier {
    let width: CGFloat
    let minHeight: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(DesignToken.Layout.sheetPadding)
            .frame(minWidth: width, minHeight: minHeight, alignment: .topLeading)
    }
}

extension View {
    func appSheet(
        width: CGFloat = DesignToken.Layout.sheetWidth,
        minHeight: CGFloat = DesignToken.Layout.sheetMinHeight
    ) -> some View {
        modifier(AppSheetModifier(width: width, minHeight: minHeight))
    }

    /// The standard content inset for tool screens and scroll views.
    func appContentPadding() -> some View {
        padding(DesignToken.Layout.contentPadding)
    }
}

/// A sheet title block: icon, title, one-line explanation and trailing actions.
struct AppSheetHeader<Trailing: View>: View {
    let icon: String
    let title: LocalizedStringKey
    private let subtitle: Text?
    @ViewBuilder var trailing: Trailing

    init(
        icon: String,
        title: LocalizedStringKey,
        subtitle: LocalizedStringKey? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.icon = icon
        self.title = title
        self.subtitle = subtitle.map { Text($0) }
        self.trailing = trailing()
    }

    /// A subtitle assembled at runtime (an SSID and a BSSID, an address), so a
    /// sheet does not need its own copy of this header to show one.
    init(
        icon: String,
        title: LocalizedStringKey,
        subtitleText: String,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.icon = icon
        self.title = title
        self.subtitle = Text(verbatim: subtitleText)
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .top, spacing: DesignToken.Spacing.medium) {
            Image(systemName: icon)
                .font(Theme.Typography.leadingGlyphLarge)
                .foregroundColor(.accentColor)
                .frame(width: Theme.Layout.sheetHeaderIconWidth)
            VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                Text(title).font(Theme.Typography.heading)
                if let subtitle {
                    subtitle
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: DesignToken.Spacing.medium)
            trailing
        }
    }
}

extension AppSheetHeader where Trailing == EmptyView {
    init(icon: String, title: LocalizedStringKey, subtitle: LocalizedStringKey? = nil) {
        self.init(icon: icon, title: title, subtitle: subtitle) { EmptyView() }
    }

    init(icon: String, title: LocalizedStringKey, subtitleText: String) {
        self.init(icon: icon, title: title, subtitleText: subtitleText) { EmptyView() }
    }
}

/// Column widths for the app's SwiftUI tables, matched to the AppKit column
/// catalog's scale so every table reads at the same density.
enum AppColumnWidth {
    static let index: CGFloat = 40
    static let tiny: CGFloat = 50
    static let small: CGFloat = 55
    static let short: CGFloat = 65
    static let compact: CGFloat = 90
    static let medium: CGFloat = 120
    static let wide: CGFloat = 150
    static let long: CGFloat = 180
    static let flexibleMin: CGFloat = 160
}

extension View {
    /// Surface for a table that sits directly on a page: the shared fill and a
    /// hairline border. Height is supplied by the caller because tables differ.
    ///
    /// A table inside an `AppCard` must not call this: the card already paints
    /// the fill and the border, and `AppTable` bleeds to its padding, so the two
    /// frames would nest. The surface carries the table's rounded corners with
    /// the same radius the cards use, so a bare table and a table on a card look
    /// alike; the rows themselves stay square and are never clipped.
    func appTableSurface(radius: CGFloat = Theme.Radius.control) -> some View {
        background(
            Theme.Surface.card,
            in: RoundedRectangle(cornerRadius: radius)
        )
        .overlay(
            RoundedRectangle(cornerRadius: radius)
                .strokeBorder(
                    DesignToken.Surface.cardStroke,
                    lineWidth: DesignToken.Stroke.hairline)
        )
    }
}
