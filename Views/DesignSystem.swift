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

    init(padding: CGFloat = DesignToken.Spacing.medium, @ViewBuilder content: () -> Content) {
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
        content.appSectionLabel()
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
}

struct StatusPill: View {
    let text: String
    var tone: StatusTone = .neutral
    var icon: String?

    var body: some View {
        HStack(spacing: DesignToken.Spacing.tight) {
            if let icon {
                Image(systemName: icon)
                    .font(Theme.Typography.badge)
                    .foregroundColor(tone.color)
            } else {
                Circle()
                    .fill(tone.color)
                    .frame(width: DesignToken.Layout.statusDot, height: DesignToken.Layout.statusDot)
            }
            Text(verbatim: text)
                .font(.caption.weight(.medium))
                .foregroundColor(.primary)
                .lineLimit(1)
        }
        .padding(.horizontal, DesignToken.Spacing.small)
        .padding(.vertical, DesignToken.Spacing.hairlineWide)
        .background(DesignToken.Surface.tintFill(tone.color), in: Capsule())
        .accessibilityElement(children: .combine)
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
        self.value = value
    }

    /// For a title that is already resolved (a model-supplied label).
    init(verbatim title: String, _ value: String) {
        self.title = Text(verbatim: title)
        self.value = value
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: DesignToken.Spacing.small) {
            title
                .font(.caption2)
                .foregroundColor(.secondary)
            Spacer()
            Text(verbatim: value)
                .font(.caption2.monospaced())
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

/// The band's display name. The legend, the spectrum lanes and a band chip each
/// carried their own copy of this switch, and only one of them was localized.
func bandLegendTitle(_ band: WiFiBand) -> String {
    switch band {
    case .band24: return String(localized: "2.4 GHz")
    case .band5: return String(localized: "5 GHz")
    case .band6: return String(localized: "6 GHz")
    case .unknown: return String(localized: "Other")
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
                .font(.caption.weight(.semibold))
        }
        .padding(.horizontal, DesignToken.Spacing.small)
        .padding(.vertical, DesignToken.Spacing.hairlineWide)
        .background(DesignToken.Surface.tintFill(AppPalette.band(band)), in: Capsule())
        .accessibilityLabel("Band \(name)")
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
                isOn ? DesignToken.Surface.tintFill(tint) : Color(nsColor: .controlBackgroundColor),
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
        .accessibilityValue(isOn ? "On" : "Off")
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
                Color(nsColor: .controlBackgroundColor),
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
