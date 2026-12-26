import AppKit
import SwiftUI

// MARK: - Surfaces

/// Horizontal inset a card applies to its content. `AppTable` reads it so a
/// table can bleed to the card's edges while ordinary text keeps the inset.
private struct CardContentPaddingKey: EnvironmentKey {
    static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
    var cardContentPadding: CGFloat {
        get { self[CardContentPaddingKey.self] }
        set { self[CardContentPaddingKey.self] = newValue }
    }
}

struct AppCard<Content: View>: View {
    private let content: Content
    private let padding: CGFloat

    /// One card inset. `ToolkitCard` read 14 pt while `AppCard` read 12, so the
    /// same card was 2 pt roomier in the toolkit than in the workspace.
    init(padding: CGFloat = DesignToken.Spacing.card, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .environment(\.cardContentPadding, padding)
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .appCardSurface()
    }
}

/// The one section caption. A call site passes either an already resolved
/// string (`text:`) or a localizable key, so screens and toolkit tools share a
/// single label instead of keeping a second type for each spelling.
struct SectionLabel: View {
    private let content: Text

    init(text: String) {
        content = Text(verbatim: text)
    }

    init(_ key: LocalizedStringKey) {
        content = Text(key)
    }

    init(text key: LocalizedStringKey) {
        content = Text(key)
    }

    var body: some View {
        content
            .appSectionLabel()
            .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Status

enum StatusTone {
    case neutral
    case good
    case warning
    case bad
    case info
    /// A probe or capture that is in flight right now.
    case running

    var color: Color {
        switch self {
        case .neutral: return AppPalette.muted
        case .good: return AppPalette.ok
        case .warning: return AppPalette.warning
        case .bad: return AppPalette.danger
        case .info: return AppPalette.info
        case .running: return .accentColor
        }
    }

    /// The tone as a word, so VoiceOver and a reader who cannot see colour
    /// still get the state next to the status text.
    var accessibilityWord: String {
        switch self {
        case .neutral: return String(localized: "Neutral")
        case .good: return String(localized: "Good")
        case .warning: return String(localized: "Warning")
        case .bad: return String(localized: "Failed")
        case .info: return String(localized: "Info")
        case .running: return String(localized: "Running")
        }
    }
}

/// The palette role of an issue severity, so an inspector, an insights card
/// and the security watch tint the same severity the same way instead of
/// keeping a private switch each.
extension IssueSeverity {
    var color: Color {
        switch self {
        case .critical: return AppPalette.danger
        case .warning: return AppPalette.warning
        case .info: return AppPalette.info
        }
    }
}

/// A status badge: tone colour, an optional glyph or dot, and the label in
/// primary text. It is the badge primitive with a tone, so a status word and a
/// type badge cannot drift into different padding.
struct StatusPill: View {
    let text: String
    var tone: StatusTone = .neutral
    var icon: String?

    var body: some View {
        AppBadge(
            text: text,
            color: tone.color,
            style: .pill,
            icon: icon,
            showsDot: icon == nil,
            labelColor: .primary
        )
        .accessibilityValue(tone.accessibilityWord)
    }
}

/// A field label on the left and a machine value on the right — the row every
/// toolkit side panel shows. The LAN scanner and the device shelf each carried
/// their own copy, one of them taking the title as `String`, which skipped the
/// catalogue and left every label in English in a localized build.
struct InspectorRow: View {
    private let title: Text
    private let value: String

    init(_ title: LocalizedStringKey, _ value: String) {
        self.title = Text(title)
        self.value = value.isEmpty ? "—" : value
    }

    /// For a title that is already resolved (a model-supplied label).
    init(verbatim title: String, _ value: String) {
        self.title = Text(verbatim: title)
        self.value = value.isEmpty ? "—" : value
    }

    /// A date-only row (WHOIS registration and expiry dates). The value is
    /// formatted here so every panel prints the same "12 Mar 2026" and the
    /// missing value is the same dash as the string rows.
    init(_ title: LocalizedStringKey, date: Date?) {
        self.init(
            title,
            date.map { $0.formatted(date: .abbreviated, time: .omitted) } ?? "—")
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DesignToken.Spacing.small) {
            title
                .font(.caption2)
                .foregroundColor(.secondary)
            Spacer()
            Text(verbatim: value)
                .font(Theme.Typography.codeCaptionSmall)
                .lineLimit(2)
                .multilineTextAlignment(.trailing)
                .textSelection(.enabled)
        }
    }
}

struct StatTile: View {
    let value: String
    let label: LocalizedStringKey
    var tint: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
            Text(verbatim: value)
                .font(Theme.Typography.metric)
                .foregroundColor(tint)
                .textSelection(.enabled)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Badges

enum AppBadgeStyle {
    /// The compact type badge radius.
    case rounded
    /// A capsule: a state word, a band label, a flag.
    case pill
}

/// One badge: text, a palette tint, a translucent fill and one of two shapes.
/// The DNS type badge, the protocol band chip and the interface's PRIMARY flag
/// each picked their own font, padding and corner radius. A badge can also
/// carry a status dot or a glyph, which is all a status pill adds.
struct AppBadge: View {
    let text: String
    var color: Color = .secondary
    var style: AppBadgeStyle = .rounded
    /// A tone glyph in front of the text (a warning sign, a check).
    var icon: String? = nil
    /// A plain tone dot when no glyph is given.
    var showsDot = false
    /// The label colour when a badge must not tint its text, such as a status
    /// pill or a chip on a coloured row.
    var labelColor: Color? = nil

    var body: some View {
        label
            .padding(.horizontal, DesignToken.Spacing.small)
            .padding(.vertical, verticalPadding)
            .background {
                switch style {
                case .rounded:
                    RoundedRectangle(cornerRadius: DesignToken.Radius.badge)
                        .fill(DesignToken.Surface.tintFill(color))
                case .pill:
                    Capsule().fill(DesignToken.Surface.tintFill(color))
                }
            }
            .accessibilityElement(children: .combine)
    }

    private var verticalPadding: CGFloat {
        switch style {
        case .rounded: return DesignToken.Spacing.hairline
        case .pill: return DesignToken.Spacing.hairlineWide
        }
    }

    private var label: some View {
        HStack(spacing: DesignToken.Spacing.tight) {
            if let icon {
                Image(systemName: icon)
                    .font(Theme.Typography.badge)
                    .foregroundColor(color)
            } else if showsDot {
                Circle()
                    .fill(color)
                    .frame(width: DesignToken.Layout.statusDot, height: DesignToken.Layout.statusDot)
            }
            Text(text)
                .font(Theme.Typography.badge)
                .foregroundColor(labelColor ?? color)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .textSelection(.enabled)
        }
    }
}

// MARK: - Settings

/// The frame every Settings page used to rebuild: a scroll view, a 680 pt
/// column, the large inset and the window background.
struct SettingsPage<Content: View>: View {
    private let maxWidth: CGFloat?
    private let content: Content

    init(maxWidth: CGFloat? = 680, @ViewBuilder content: () -> Content) {
        self.maxWidth = maxWidth
        self.content = content()
    }

    var body: some View {
        ScrollView {
            if let maxWidth {
                column.frame(maxWidth: maxWidth, alignment: .leading)
            } else {
                column
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.Surface.window)
    }

    private var column: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.large) {
            content
        }
        .padding(DesignToken.Spacing.large)
    }
}

// MARK: - Banners

/// What a banner is saying. The tone picks the glyph, the tint and the fill, so
/// a warning reads the same in a toolkit, the monitor and the menu bar.
enum BannerTone {
    case info
    case success
    case warning
    case danger

    var color: Color {
        switch self {
        case .info: return AppPalette.info
        case .success: return AppPalette.ok
        case .warning: return AppPalette.warning
        case .danger: return AppPalette.danger
        }
    }

    var fill: Color { color.opacity(0.10) }

    var defaultIcon: String {
        switch self {
        case .info: return "info.circle.fill"
        case .success: return "checkmark.circle.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .danger: return "exclamationmark.octagon.fill"
        }
    }
}

/// Where a banner sits. `block` is an inset card inside a tool; `strip` is a
/// full-width row under a toolbar, closed by a hairline.
enum BannerStyle {
    case block
    case strip
}

/// The one warning/notice/error banner: glyph, optional bold title, message and
/// an action slot.
///
/// `ToolkitErrorBanner`, `RuleNoticeBanner`, `ErrorBanner`, `StaleDataBanner`,
/// `ScanHealthBanner`, the location prompt and a dozen hand-built fills each
/// chose their own icon, opacity, padding and corner radius.
struct AppBanner<Actions: View>: View {
    private let message: Text
    private let title: Text?
    private let tone: BannerTone
    private let icon: String
    private let style: BannerStyle
    private let actions: Actions

    init(
        _ message: Text,
        title: Text? = nil,
        tone: BannerTone = .info,
        icon: String? = nil,
        style: BannerStyle = .block,
        @ViewBuilder actions: () -> Actions
    ) {
        self.message = message
        self.title = title
        self.tone = tone
        self.icon = icon ?? tone.defaultIcon
        self.style = style
        self.actions = actions()
    }

    var body: some View {
        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
            Image(systemName: icon)
                .foregroundColor(tone.color)
            VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                if let title {
                    title.font(Theme.Typography.captionEmphasis)
                }
                message
                    .font(title == nil ? .caption : .caption2)
                    .foregroundColor(title == nil ? .primary : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            actions
        }
        .modifier(BannerChrome(tone: tone, style: style))
    }
}

extension AppBanner where Actions == EmptyView {
    init(
        _ message: Text,
        title: Text? = nil,
        tone: BannerTone = .info,
        icon: String? = nil,
        style: BannerStyle = .block
    ) {
        self.init(
            message, title: title, tone: tone, icon: icon, style: style,
            actions: { EmptyView() })
    }
}

private struct BannerChrome: ViewModifier {
    let tone: BannerTone
    let style: BannerStyle

    func body(content: Content) -> some View {
        switch style {
        case .block:
            content
                .padding(DesignToken.Spacing.compact)
                .background(
                    tone.fill,
                    in: RoundedRectangle(cornerRadius: DesignToken.Radius.control))
        case .strip:
            content
                .padding(.horizontal, DesignToken.Spacing.compact)
                .padding(.vertical, DesignToken.Spacing.tight)
                .background(tone.fill)
                .overlay(
                    Rectangle().frame(height: Theme.Stroke.hairline)
                        .foregroundColor(DesignToken.Surface.tintStroke(tone.color)),
                    alignment: .bottom)
        }
    }
}

// MARK: - Empty states

/// The one "nothing to show" block: a glyph, a title, an optional explanation,
/// optional details and optional actions.
///
/// The Toolkit had its own copy, the Wi-Fi workspace another (`EmptyScanView`),
/// and Monitor, Spectrum, Snapshots, Interfaces, Insights, Protocols, Raw Data
/// and the offline capture each rebuilt the same stack. The message width was
/// 380, 420, 460 or 480 pt depending on the screen, so the same sentence wrapped
/// differently a tab apart.
struct AppEmptyState<Details: View, Actions: View>: View {
    private let icon: String
    private let title: Text
    private let message: Text?
    private let details: Details
    private let actions: Actions

    init(
        icon: String,
        title: Text,
        message: Text? = nil,
        @ViewBuilder details: () -> Details,
        @ViewBuilder actions: () -> Actions
    ) {
        self.icon = icon
        self.title = title
        self.message = message
        self.details = details()
        self.actions = actions()
    }

    var body: some View {
        VStack(spacing: Theme.Spacing.medium) {
            Image(systemName: icon)
                .font(Theme.Typography.emptyStateIcon)
                .foregroundColor(Theme.Surface.emptyStateGlyph)
            title
                .font(Theme.Typography.cardTitle)
            if let message {
                message
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: Theme.Layout.emptyStateMessageWidth)
            }
            details
            actions
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Theme.Layout.emptyStatePadding)
    }
}

extension AppEmptyState where Details == EmptyView, Actions == EmptyView {
    init(icon: String, title: Text, message: Text? = nil) {
        self.init(
            icon: icon, title: title, message: message,
            details: { EmptyView() }, actions: { EmptyView() })
    }
}

extension AppEmptyState where Details == EmptyView {
    init(
        icon: String,
        title: Text,
        message: Text? = nil,
        @ViewBuilder actions: () -> Actions
    ) {
        self.init(
            icon: icon, title: title, message: message,
            details: { EmptyView() }, actions: actions)
    }
}

extension AppEmptyState where Actions == EmptyView {
    init(
        icon: String,
        title: Text,
        message: Text? = nil,
        @ViewBuilder details: () -> Details
    ) {
        self.init(
            icon: icon, title: title, message: message,
            details: details, actions: { EmptyView() })
    }
}

// MARK: - Result headers

/// The leading mark of a result header: an SF Symbol, a flag or a score. The
/// glyph slot is fixed, so the title starts at the same x whether the card
/// shows a symbol, an emoji or a number.
enum ResultGlyph {
    case none
    case symbol(String, Color = .accentColor)
    case emoji(String)
    case score(String, Color = .primary)
}

/// The one "this is the result" card: a leading mark, a title, an optional
/// machine line, free details and the verdict on the trailing edge.
///
/// GeoIP, Whois, Roaming Test, Internet Check, Uptime, Known Networks, the DNS
/// mail report and the speed grade each carried a near-identical copy. The
/// glyph was `verdictGlyph` in some and a literal 40/42/92 pt in others, the
/// label gap alternated between `micro` and `tight`, and only two copies
/// reserved `verdictGlyphWidth`, so the same card put its title at a different
/// x on every screen.
struct ResultHeader<Details: View, Trailing: View>: View {
    private let glyph: ResultGlyph
    private let title: Text
    private let subtitle: Text?
    private let showsCard: Bool
    private let wash: Color?
    private let details: Details
    private let trailing: Trailing

    init(
        title: Text,
        subtitle: Text? = nil,
        glyph: ResultGlyph = .none,
        showsCard: Bool = true,
        wash: Color? = nil,
        @ViewBuilder details: () -> Details,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.glyph = glyph
        self.title = title
        self.subtitle = subtitle
        self.showsCard = showsCard
        self.wash = wash
        self.details = details()
        self.trailing = trailing()
    }

    var body: some View {
        Group {
            if showsCard {
                row
                    .padding(Theme.Spacing.card)
                    .appCardSurface()
            } else {
                row
            }
        }
    }

    @ViewBuilder
    private var row: some View {
        let content = HStack(alignment: .top, spacing: Theme.Spacing.card) {
            glyphView
            VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                title
                    .font(Theme.Typography.heading)
                if let subtitle {
                    subtitle
                        .font(.caption.monospaced())
                        .foregroundColor(.secondary)
                        .textSelection(.enabled)
                }
                details
            }
            Spacer(minLength: 0)
            trailing
        }
        .frame(maxWidth: .infinity, alignment: .leading)

        if let wash {
            content
                .padding(Theme.Spacing.tight)
                .background(
                    wash.opacity(0.06),
                    in: RoundedRectangle(cornerRadius: Theme.Radius.control))
        } else {
            content
        }
    }

    @ViewBuilder
    private var glyphView: some View {
        switch glyph {
        case .none:
            EmptyView()
        case .symbol(let name, let color):
            Image(systemName: name)
                .font(Theme.Typography.verdictGlyph)
                .foregroundColor(color)
                .frame(width: Theme.Typography.verdictGlyphWidth)
        case .emoji(let text):
            Text(text)
                .font(Theme.Typography.verdictGlyph)
                .frame(width: Theme.Typography.verdictGlyphWidth)
        case .score(let text, let color):
            Text(text)
                .font(Theme.Typography.resultScore)
                .foregroundColor(color)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(width: Theme.Typography.verdictGlyphWidth * 2, alignment: .leading)
        }
    }
}

extension ResultHeader where Details == EmptyView {
    init(
        title: Text,
        subtitle: Text? = nil,
        glyph: ResultGlyph = .none,
        showsCard: Bool = true,
        wash: Color? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.init(
            title: title, subtitle: subtitle, glyph: glyph, showsCard: showsCard, wash: wash,
            details: { EmptyView() }, trailing: trailing)
    }
}

extension ResultHeader where Trailing == EmptyView {
    init(
        title: Text,
        subtitle: Text? = nil,
        glyph: ResultGlyph = .none,
        showsCard: Bool = true,
        wash: Color? = nil,
        @ViewBuilder details: () -> Details
    ) {
        self.init(
            title: title, subtitle: subtitle, glyph: glyph, showsCard: showsCard, wash: wash,
            details: details, trailing: { EmptyView() })
    }
}

extension ResultHeader where Details == EmptyView, Trailing == EmptyView {
    init(
        title: Text,
        subtitle: Text? = nil,
        glyph: ResultGlyph = .none,
        showsCard: Bool = true,
        wash: Color? = nil
    ) {
        self.init(
            title: title, subtitle: subtitle, glyph: glyph, showsCard: showsCard, wash: wash,
            details: { EmptyView() }, trailing: { EmptyView() })
    }
}

struct BandChip: View {
    let band: WiFiBand

    private var name: String { bandLegendTitle(band) }

    var body: some View {
        HStack(spacing: DesignToken.Spacing.tight) {
            Circle()
                .fill(AppPalette.band(band))
                .frame(width: DesignToken.Layout.statusDot, height: DesignToken.Layout.statusDot)
            Text(verbatim: name)
                .font(Theme.Typography.captionEmphasis)
        }
        .padding(.horizontal, DesignToken.Spacing.small)
        .padding(.vertical, DesignToken.Spacing.hairlineWide)
        .background(DesignToken.Surface.tintFill(AppPalette.band(band)), in: Capsule())
        .accessibilityLabel(Text(String(format: String(localized: "Band %@"), name)))
    }
}

/// One toggle chip for filters, bands and scan modes. The selected state uses
/// the tinted surface pair, so a chip in the analyzer bar and one in the filter
/// popover read as the same control.
struct AppChip: View {
    let title: String
    var systemImage: String? = nil
    var tint: Color = .accentColor
    var isOn: Bool
    var badge: String? = nil

    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: DesignToken.Spacing.tight) {
                if let systemImage {
                    Image(systemName: systemImage)
                }
                Text(verbatim: title)
                    .lineLimit(1)
                if let badge {
                    Text(verbatim: badge)
                        .font(Theme.Typography.badge)
                        .padding(.horizontal, DesignToken.Spacing.tight)
                        .padding(.vertical, DesignToken.Spacing.hairline)
                        .background(DesignToken.Surface.tintFill(tint), in: Capsule())
                }
            }
            .font(Theme.Typography.chip)
            .foregroundColor(isOn ? tint : .secondary)
            .padding(.horizontal, DesignToken.Spacing.tight)
            .frame(minWidth: DesignToken.Control.chipMinWidth, minHeight: DesignToken.Toolbar.height)
            .background(
                isOn ? DesignToken.Surface.tintFill(tint) : Theme.Surface.panel,
                in: RoundedRectangle(cornerRadius: DesignToken.Radius.control)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DesignToken.Radius.control)
                    .stroke(
                        isOn ? DesignToken.Surface.tintStroke(tint) : DesignToken.Surface.border,
                        lineWidth: DesignToken.Stroke.hairline)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(isOn ? String(localized: "On") : String(localized: "Off"))
    }
}

// MARK: - Toolbar

extension View {
    /// The shared toolbar chrome: one height, one radius, one stroke. Apply it
    /// to the label of a toolbar button or menu so every control on the bar
    /// reads as the same family.
    func appToolbarChrome(isActive: Bool = false) -> some View {
        frame(height: DesignToken.Toolbar.height)
            .background(
                Theme.Surface.panel,
                in: RoundedRectangle(cornerRadius: DesignToken.Radius.control)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DesignToken.Radius.control)
                    .strokeBorder(
                        isActive
                            ? Color.accentColor.opacity(DesignToken.Toolbar.activeStrokeOpacity)
                            : Color.secondary.opacity(DesignToken.Toolbar.strokeOpacity),
                        lineWidth: DesignToken.Stroke.hairline)
            )
    }
}

/// Icon-only toolbar control with the shared chrome and a mandatory tooltip and
/// accessibility label, so no new unlabelled glyph reaches a toolbar.
struct ToolbarIconButton: View {
    let systemImage: String
    let label: String
    let help: String
    var isActive = false
    var tint: Color?

    let action: () -> Void

    var body: some View {
        AppIconButton(
            systemImage: systemImage,
            label: LocalizedStringKey(label),
            tint: tint,
            isActive: isActive,
            action: action
        )
        .help(help)
    }
}

/// One label + chrome for every dropdown in the app.
///
/// Menus used to be a mix of bare `Picker`s, icon-only menus and full-width
/// labels. A `Menu` with this label reads as the same control on the analyzer
/// toolbar, the filter bar and the toolkit headers, and it always shows the
/// current value plus the chevron that says "this opens a list".
struct AppMenuLabel: View {
    let title: String
    var systemImage: String?
    var isActive = false
    var showsChevron = true

    var body: some View {
        HStack(spacing: DesignToken.Spacing.tight) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(Theme.Typography.menuIcon)
            }
            Text(LocalizedStringKey(title))
                .font(.caption)
                .lineLimit(1)
            if showsChevron {
                Image(systemName: "chevron.down")
                    .font(Theme.Typography.chevron)
                    .foregroundColor(.secondary)
            }
        }
        .foregroundColor(isActive ? .accentColor : .primary)
        .padding(.horizontal, Theme.Control.horizontalPadding)
        .appToolbarChrome(isActive: isActive)
        .accessibilityHidden(true)
    }
}

/// Icon-only dropdown label: same chrome and side padding as `AppMenuLabel`,
/// so a gear or a share glyph is not a tighter button than the text menus next
/// to it. Menus without a title used to frame the glyph directly, which left
/// the icon touching the edge of its control.
struct AppIconMenuLabel: View {
    let systemImage: String
    var isActive = false

    var body: some View {
        Image(systemName: systemImage)
            .font(Theme.Typography.menuIcon)
            .foregroundColor(isActive ? .accentColor : .primary)
            .frame(width: Theme.Control.iconWidth - Theme.Control.horizontalPadding * 2)
            .padding(.horizontal, Theme.Control.horizontalPadding)
            .appToolbarChrome(isActive: isActive)
            .accessibilityHidden(true)
    }
}

// MARK: - Panels

/// A draggable divider between two panels: the hairline itself plus a wider
/// transparent grab strip, because a 1 pt line is impossible to hit. Each
/// splitter used to spell this out — line, strip, cursor, drag — so the hit
/// area and the cursor could differ from panel to panel.
///
/// The view reports raw drag translation; the owner turns it into a size, since
/// only the owner knows which way its panel grows and where its limits are.
struct PanelResizer: View {
    enum Axis {
        /// Splits a leading panel from a trailing one; drags horizontally.
        case vertical
        /// Splits a top panel from a bottom one; drags vertically.
        case horizontal
    }

    var axis: Axis = .vertical
    var onChanged: (CGFloat) -> Void
    var onEnded: () -> Void

    private var cursor: NSCursor {
        axis == .vertical ? .resizeLeftRight : .resizeUpDown
    }

    var body: some View {
        Rectangle()
            .fill(Color(nsColor: .separatorColor))
            .frame(
                width: axis == .vertical ? Theme.Stroke.hairline : nil,
                height: axis == .horizontal ? Theme.Stroke.hairline : nil
            )
            .overlay(
                Rectangle()
                    .fill(Color.clear)
                    .frame(
                        width: axis == .vertical ? Theme.Layout.resizerGrabWidth : nil,
                        height: axis == .horizontal ? Theme.Layout.resizerGrabWidth : nil
                    )
                    .contentShape(Rectangle())
                    .onHover { inside in
                        if inside {
                            cursor.push()
                        } else {
                            NSCursor.pop()
                        }
                    }
            )
            .gesture(
                DragGesture()
                    .onChanged { value in
                        onChanged(
                            axis == .vertical
                                ? value.translation.width : value.translation.height)
                    }
                    .onEnded { _ in onEnded() }
            )
    }
}

extension View {
    /// The shared dropdown chrome: borderless, intrinsic width, no bezel — the
    /// label carries the chrome via `appToolbarChrome`/`AppMenuLabel`.
    func appMenuStyle() -> some View {
        menuStyle(.borderlessButton)
            .fixedSize()
    }
}
