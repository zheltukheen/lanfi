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
    let subtitle: LocalizedStringKey
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .top, spacing: DesignToken.Spacing.medium) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(.accentColor)
                .frame(width: 26)
            VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                Text(title).font(.title3.bold())
                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: DesignToken.Spacing.medium)
            trailing
        }
    }
}

extension AppSheetHeader where Trailing == EmptyView {
    init(icon: String, title: LocalizedStringKey, subtitle: LocalizedStringKey) {
        self.init(icon: icon, title: title, subtitle: subtitle) { EmptyView() }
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
    /// frames would nest. Either way the surface stays square. A table is the
    /// content of its container, so its header and striped rows reach that
    /// container's edges the way the AppKit analyzer's rows do; a rounded,
    /// clipped frame cut the corners off the header and the outer rows.
    /// Rounding belongs to the card or panel that wraps the table.
    func appTableSurface() -> some View {
        background(Color(nsColor: .textBackgroundColor))
            .overlay(
                Rectangle()
                    .strokeBorder(
                        DesignToken.Surface.cardStroke,
                        lineWidth: DesignToken.Stroke.hairline)
            )
    }
}
