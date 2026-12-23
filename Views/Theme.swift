import SwiftUI
import LanFiCore

/// The app's single design contract.
///
/// Every screen, panel and sheet reads its spacing, radii, strokes, layout
/// sizes, typography, surfaces and control metrics from here. A number that
/// describes how the app looks belongs in this file; a screen that invents its
/// own is a bug, not a style. `DesignToken` and `AppPalette` remain as aliases
/// of `Theme` and `Theme.Palette` so the rest of the codebase keeps its
/// call sites while the values themselves live in exactly one place.
enum Theme {
    enum Spacing {
        static let hairline: CGFloat = 2
        /// Vertical inset inside a pill, chip or keycap. Three views computed it
        /// as `hairline + 1`; it is one step, named here.
        static let hairlineWide: CGFloat = 3
        static let tight: CGFloat = 4
        /// Icon-to-label gap inside a row. Screen code used 6 by hand; the step
        /// between `tight` and `small` is the one the views actually needed.
        static let micro: CGFloat = 6
        static let small: CGFloat = 8
        static let medium: CGFloat = 12
        static let large: CGFloat = 16
        static let compact: CGFloat = 10
        static let card: CGFloat = 14
        static let sheet: CGFloat = 20
        static let section: CGFloat = 24
        static let emptyState: CGFloat = 30
    }

    enum Radius {
        static let tiny: CGFloat = 2
        static let badge: CGFloat = 4
        static let control: CGFloat = 7
        static let card: CGFloat = 10
        static let sheet: CGFloat = 14
    }

    enum Stroke {
        static let hairline: CGFloat = 1
        static let emphasis: CGFloat = 1.5
    }

    /// Letterspacing for uppercased labels. An uppercased heading is tracked so
    /// the small letters do not collapse; screens picked 0.4, 0.5, 0.6 and 0.8
    /// by hand for the two sizes this role has.
    enum Tracking {
        /// A section header, as `appSectionLabel` draws it.
        static let sectionLabel: CGFloat = 0.6
        /// A badge or a palette group title: smaller type, so it needs more.
        static let badge: CGFloat = 0.8
    }

    /// Shared geometry. Screens used to hard-code `.padding(DesignToken.Spacing.sheet)` and
    /// `.frame(minWidth: 600, minHeight: 420)` independently; these values keep
    /// sheets, panels and windows on one rhythm.
    enum Layout {
        static let contentPadding: CGFloat = 18
        static let sheetPadding: CGFloat = 20
        /// Wide enough for the sidebar, the table with its default columns and
        /// the 300 pt inspector at once. At 1160 the root stack overflowed and
        /// centred itself, so the sidebar itself slid off the left edge; 1280
        /// is the width where every control still fits.
        static let windowMinWidth: CGFloat = 1280
        static let windowMinHeight: CGFloat = 700
        static let sheetWidth: CGFloat = 620
        static let sheetWidthCompact: CGFloat = 470
        static let sheetWidthWide: CGFloat = 900
        static let emptyStatePadding: CGFloat = 36
        /// The reading width of an empty state's explanation. Screens used
        /// 380, 420, 460 and 480 pt for the same paragraph.
        static let emptyStateMessageWidth: CGFloat = 420
        /// A search field that sits in a toolbar row rather than a sidebar.
        static let compactFieldHeight: CGFloat = 22
        static let sheetMinHeight: CGFloat = 430
        static let settingsWidth: CGFloat = 880
        static let settingsHeight: CGFloat = 660
        /// The narrowest detail column a settings page can use before its form
        /// labels wrap.
        static let settingsDetailMinWidth: CGFloat = 460
        static let settingsSidebarMin: CGFloat = 180
        static let settingsSidebarIdeal: CGFloat = 200
        static let settingsSidebarMax: CGFloat = 240
        static let inspectorWidth: CGFloat = 268
        static let controlWidthSmall: CGFloat = 100
        /// Compact picker, segmented control or narrow field on a tool row.
        static let controlWidthMedium: CGFloat = 120
        /// A picker, short field or slider that needs a little more room than
        /// the medium width because its longest option is a word ("10 seconds",
        /// "1 hour", "2.4 GHz", an interface name, a MAC prefix). The toolkit
        /// asked for 140, 150 and 160 pt by hand for this one role.
        static let controlWidthComfortable: CGFloat = 150
        static let controlWidth: CGFloat = 240
        static let controlWidthLarge: CGFloat = 320
        /// A picker or segmented control whose options are whole words
        /// ("5 minutes", "Single file", a DNS mode). At the medium width they
        /// truncate; the capture grid, the DNS mode switch and the host filter
        /// all settled on this one value.
        static let controlWidthWide: CGFloat = 220
        /// Diameter of a status dot in a legend, a list row or the menu strip.
        /// Screens drew the same dot at 6 and at 7 pt.
        static let statusDot: CGFloat = 7
        /// The same marker where the row is a legend or the menu strip: dense
        /// enough that 7 pt crowded the text beside it.
        static let statusDotSmall: CGFloat = 5
        static let formLabelColumn: CGFloat = 120
        /// The transparent grab strip laid over a panel divider. A hairline is
        /// impossible to grab, so every splitter widens its hit area to this.
        static let resizerGrabWidth: CGFloat = 9
        /// The leading slot of a symbol that starts a row, so the text beside it
        /// begins at the same x on every list. Rows drew this at 14, 16 and 18 pt.
        static let rowIconSlot: CGFloat = 18
        /// A chart legend's colour swatch. The RF overview drew the same mark as
        /// 16x8 in its row legend and 14x7 in its item legend.
        static let legendSwatchWidth: CGFloat = 16
        static let legendSwatchHeight: CGFloat = 8
        /// The slot a sheet header's leading glyph sits in, so the title beside
        /// it starts at the same x in every sheet.
        static let sheetHeaderIconWidth: CGFloat = 26
        /// The disclosure chevron slot in `AppDisclosureGroup`.
        static let chevronSlot: CGFloat = 12
        /// The menu-bar popover's width.
        static let menuBarWidth: CGFloat = 320
        /// The live sparkline in the menu-bar icon.
        static let menuBarSparklineWidth: CGFloat = 34
        static let menuBarSparklineHeight: CGFloat = 12
        /// A sparkline inside a menu-bar card.
        static let sparklineHeight: CGFloat = 24
        /// The ⌘K palette's frame.
        static let paletteWidth: CGFloat = 560
        static let paletteHeight: CGFloat = 420
    }

    /// One toolbar rhythm for the Wi-Fi workspace and the toolkit header.
    enum Toolbar {
        static let height: CGFloat = 28
        static let iconWidth: CGFloat = 32
        static let spacing: CGFloat = 8
        static let strokeOpacity: Double = 0.2
        static let activeStrokeOpacity: Double = 0.55
    }

    /// Semantic type. Fonts are declared by role, not by point size at the call
    /// site, so a label, a badge and a chevron cannot drift apart between
    /// screens that should look the same.
    enum Typography {
        /// Section headers inside cards and panels.
        static let sectionLabel = Font.system(size: 10, weight: .semibold)
        /// The title of a card or a named block inside one: Settings cards,
        /// inspector sections, toolkit panels, empty states. Sheets and result
        /// headers use the larger `heading`; a small uppercased caption uses
        /// `sectionLabel`.
        static let cardTitle = Font.headline
        /// Inline “key” text beside a value.
        static let caption = Font.caption
        /// Table column headers. Larger than a section label because a header
        /// sits next to the data it names, not above a card.
        static let tableHeader = Font.system(size: 12, weight: .semibold)
        /// Smallest legible label: chart annotations, pills, chips.
        static let micro = Font.system(size: 8, weight: .semibold)
        /// One-letter or one-digit glyphs in status pills and badges.
        static let badge = Font.system(size: 9, weight: .semibold)
        /// Chevrons and other disclosure glyphs.
        static let chevron = Font.system(size: 8, weight: .semibold)
        /// Icons inside menus and filters.
        static let menuIcon = Font.system(size: 10, weight: .semibold)
        /// Icons inside text buttons.
        static let controlIcon = Font.system(size: 11, weight: .semibold)
        /// Icons inside icon-only toolbar buttons.
        static let toolbarIcon = Font.system(size: 12, weight: .medium)
        /// Filter and mode chips.
        static let chip = Font.system(size: 11, weight: .semibold, design: .rounded)
        /// Large numbers: stat tiles and summary blocks.
        static let metric = Font.system(size: 17, weight: .semibold, design: .rounded)
        /// The same number in a dense header row (toolkit metrics).
        static let metricSmall = Font.system(.callout, design: .rounded).weight(.semibold)
        /// A card-level number: the connected network name or a grade.
        static let metricLarge = Font.system(size: 22, weight: .semibold, design: .rounded)
        /// A long machine value at reading size (an address block).
        static let codeLarge = Font.system(size: 22, weight: .semibold, design: .monospaced)
        /// A glyph that leads a row: an interface, a topic, a node.
        static let rowGlyph = Font.system(size: 18)
        /// Addresses, MACs, ports and other machine text.
        static let code = Font.system(size: 11, design: .monospaced)
        /// The glyph at the centre of an empty state. Every screen drew its own
        /// (24…64 pt), so the same "nothing here yet" looked different per tab.
        static let emptyStateIcon = Font.system(size: 40, weight: .regular)
        /// The same glyph in a narrow place: the palette, an inspector hint.
        static let emptyStateIconSmall = Font.system(size: 26, weight: .regular)
        /// The hero glyph on a diagnostic card (internet verdict, GeoIP flag,
        /// certificate, roaming link, uptime target). These were 28…38 pt, so
        /// the same kind of card changed weight from tool to tool.
        static let verdictGlyph = Font.system(size: 32, weight: .regular)
        /// The fixed leading slot a verdict glyph sits in, so the text beside
        /// it starts at the same x on every card.
        static let verdictGlyphWidth: CGFloat = 40
        /// Tab strip labels. The tab bar drew 13 pt directly, so a tab and a
        /// chip could drift apart in weight and size.
        static let tabItem = Font.system(size: 13, weight: .regular)
        static let tabItemSelected = Font.system(size: 13, weight: .medium)
        /// Sub-caption: a legend line under a chart, a unit beside a value.
        static let captionSmall = Font.system(size: 9)
        /// Machine text at sub-caption size: a short payload, a port, a code.
        static let codeSmall = Font.system(size: 9, design: .monospaced)
        /// Text drawn straight into a chart canvas: axis ticks, m/ft marks,
        /// channel numbers. Eight screens each picked their own 7–9 pt.
        static let annotation = Font.system(size: 8)
        /// A value in the menu-bar strip. The strip drew 11 pt rounded text by
        /// hand in three places, each slightly differently.
        static let menuBarValue = Font.system(size: 11, weight: .medium, design: .rounded)
        /// A sheet heading or the title of a result card. Sheets and result
        /// headers both picked `title3.bold()` by hand in 27 places before the
        /// role was named.
        static let heading = Font.title3.bold()
        /// A page or topic title larger than a sheet heading: the Help topic,
        /// the inspector network name, an empty-state title. Drawn as
        /// `title2.bold()` by hand in nine places.
        static let pageTitle = Font.title2.bold()
        /// A leading glyph at title3 size: an inspector device icon, a QR
        /// card mark, a survey mode hint. Drawn as `.title3` in eight places.
        static let leadingGlyph = Font.title3
        /// A leading glyph at title2 size: a sheet header icon beside the
        /// heading it introduces. Drawn as `.title2` in six places.
        static let leadingGlyphLarge = Font.title2
        /// Machine output at caption size: a tool console log, an install
        /// transcript. One step up from `code` (11 pt) so a long log stays
        /// readable in a small panel.
        static let codeCaption = Font.system(.caption, design: .monospaced)
        /// The same output at caption2 size, for a cramped install row.
        static let codeCaptionSmall = Font.system(.caption2, design: .monospaced)
        /// A CIDR value in a subnet summary: a title2 rounded semibold number
        /// with a plain prefix beside it.
        static let cidrValue = Font.system(.title2, design: .rounded).weight(.semibold)
        /// A caption that carries a label: a banner title, a card header, a
        /// small field heading. Screens wrote `.caption.weight(.semibold)` by
        /// hand.
        static let captionEmphasis = Font.caption.weight(.semibold)
        /// Ordinary reading text: a list row title, a search field, a help
        /// paragraph. `.callout` was picked at the call site in several views.
        static let bodyText = Font.callout
        /// The leading score of a result card: a mail-check count, a bufferbloat
        /// grade. Drawn at 40 and 42 pt by hand in two tools.
        static let resultScore = Font.system(size: 40, weight: .bold, design: .rounded)
        /// A large reading inside a card, such as the locator's RSSI, which was
        /// a literal 54 pt before this role existed.
        static let readingValue = Font.system(size: 54, weight: .semibold, design: .rounded)
        /// The headline number of a page or a status panel.
        static let displayNumber = Font.system(size: 30, weight: .bold, design: .rounded)
    }

    /// Role-based colours for surfaces, borders and fills. System colours adapt
    /// to light/dark and increased contrast on their own.
    enum Surface {
        /// The window background every page, popover and sheet header sits on.
        static let window = Color(nsColor: .windowBackgroundColor)
        /// Content card background.
        static let card = Color(nsColor: .textBackgroundColor)
        /// A panel that sits directly on the window background (toolbars,
        /// sidebars, secondary strips).
        static let panel = Color(nsColor: .controlBackgroundColor)
        /// Text and glyphs drawn on an accent or selection fill: a primary
        /// button, a selected list row. White in both appearances, named here
        /// so a call site does not keep its own literal.
        static let onAccent = Color.white
        /// A secondary line on the same fill.
        static let onAccentMuted = Color.white.opacity(0.75)
        /// Hairline around a card.
        static let cardStroke = Color.primary.opacity(0.08)
        /// Hairline around a control or a nested panel.
        static let border = Color.secondary.opacity(0.12)
        /// Column and section rule inside a table or list. Stronger than a
        /// card border: it has to separate data, not just an edge.
        static let divider = Color.secondary.opacity(0.22)
        /// Very light fill behind an alternating row or an inset block.
        static let subtleFill = Color.secondary.opacity(0.06)
        /// Fill behind a warning banner or block.
        static let warningFill = Color.orange.opacity(0.10)
        /// Fill behind a failure banner or block.
        static let dangerFill = Color.red.opacity(0.10)
        /// Fill of a control that needs to stand off its bar (search fields,
        /// inline chips in a toolbar).
        static let controlFill = Color.secondary.opacity(0.09)
        /// Fill behind an informational banner.
        static let accentFill = Color.accentColor.opacity(0.08)
        /// Fill behind a selected row.
        static let selectionFill = Color.accentColor.opacity(0.16)
        /// Rail behind a progress capsule. Lighter than the bar so the filled
        /// part still reads, heavier than a plain inset fill.
        static let trackFill = Color.secondary.opacity(0.15)
        /// Empty-state glyphs and other intentional placeholders. One opacity,
        /// where screens used 0.2, 0.3, 0.35 and 0.4.
        static let emptyStateGlyph = Color.secondary.opacity(0.3)
        /// A control or marker that is off: an unselected filter row, a clear
        /// button with nothing to clear, the dot of a down interface or an
        /// offline device. Screens drew it at 0.35 and at 0.4, so the same
        /// "off" read differently a tab apart.
        static let inactive = Color.secondary.opacity(0.35)
        /// Fill of a card tinted with a band, status or category colour.
        static func tintFill(_ color: Color) -> Color { color.opacity(0.12) }
        /// Hairline of a tinted card.
        static func tintStroke(_ color: Color) -> Color { color.opacity(0.30) }
    }

    /// Control metrics. A button, an icon button and a menu label share these
    /// so every control on a bar is the same height.
    enum Control {
        static let height = Toolbar.height
        static let iconWidth = Toolbar.iconWidth
        static let chipMinWidth: CGFloat = 30
        static let horizontalPadding = Spacing.small
    }

    /// Semantic colour roles.
    ///
    /// Every role resolves to a measured pair of steps rather than a system
    /// accent: the hue carries the meaning, and both steps clear WCAG 4.5:1 on
    /// the card surface they are read on (`ContrastAuditTests` measures them).
    /// `NSColor`'s dynamic provider picks the step per appearance, so call
    /// sites stay one line and high-contrast appearances resolve too.
    enum Palette {
        static var ok: Color { color(.success) ?? adaptive(AccessiblePalette.tone(.success)) }
        static var warning: Color {
            color(.warning) ?? adaptive(AccessiblePalette.tone(.warning))
        }
        static var danger: Color { color(.danger) ?? adaptive(AccessiblePalette.tone(.danger)) }
        static var info: Color { color(.info) ?? adaptive(AccessiblePalette.tone(.info)) }
        static var muted: Color { .secondary }

        static func band(_ band: WiFiBand) -> Color {
            switch band {
            case .band24: return color(.band24) ?? adaptive(AccessiblePalette.tone(.band24))
            case .band5: return color(.band5) ?? adaptive(AccessiblePalette.tone(.band5))
            case .band6: return color(.band6) ?? adaptive(AccessiblePalette.tone(.band6))
            case .unknown: return .gray
            }
        }

        static func quality(_ score: Int) -> Color {
            switch QualityGrade(score: score) {
            case .excellent: return color(.excellent) ?? adaptive(AccessiblePalette.tone(.excellent))
            case .good: return color(.good) ?? adaptive(AccessiblePalette.tone(.good))
            case .fair: return color(.fair) ?? adaptive(AccessiblePalette.tone(.fair))
            case .poor: return color(.poor) ?? adaptive(AccessiblePalette.tone(.poor))
            }
        }

        /// `nil` unless the user opted into the colour-blind-safe palette.
        private static func color(_ role: AccessibilityPalette.Role) -> Color? {
            guard AccessibilityPalette.isEnabled else { return nil }
            return adaptive(AccessibilityPalette.tone(for: role))
        }

        /// One `Color` whose value follows the appearance it is drawn in.
        private static func adaptive(_ tone: ContrastAudit.Tone) -> Color {
            Color(
                nsColor: NSColor(name: nil) { appearance in
                    let resolved = appearance.bestMatch(from: [
                        .darkAqua, .accessibilityHighContrastDarkAqua,
                        .aqua, .accessibilityHighContrastAqua,
                    ])
                    let isDark =
                        resolved == .darkAqua || resolved == .accessibilityHighContrastDarkAqua
                    let rgb = tone.color(dark: isDark)
                    return NSColor(
                        srgbRed: rgb.red / 255, green: rgb.green / 255, blue: rgb.blue / 255,
                        alpha: 1)
                })
        }
    }
}

/// Backwards-compatible names. The values live in `Theme`.
typealias DesignToken = Theme
typealias AppPalette = Theme.Palette

// MARK: - Shared surfaces

extension View {
    /// The one card surface: fill, rounded corners and a hairline border.
    /// `tint` replaces the neutral fill and hairline with
    /// the tint at panel strength, so a band- or status-coloured card is still
    /// the same object with the same radius and stroke width.
    func appCardSurface(
        radius: CGFloat = Theme.Radius.card,
        fill: Color = Theme.Surface.card,
        tint: Color? = nil,
        strokeWidth: CGFloat = Theme.Stroke.hairline
    ) -> some View {
        let surface = tint.map(Theme.Surface.tintFill) ?? fill
        let stroke = tint.map(Theme.Surface.tintStroke) ?? Theme.Surface.cardStroke
        return background(surface, in: RoundedRectangle(cornerRadius: radius))
            .overlay(
                RoundedRectangle(cornerRadius: radius)
                    .strokeBorder(stroke, lineWidth: strokeWidth)
            )
    }

    /// Nested panel inside a card: border only, no second fill.
    func appPanelBorder(
        radius: CGFloat = Theme.Radius.control
    ) -> some View {
        overlay(
            RoundedRectangle(cornerRadius: radius)
                .strokeBorder(Theme.Surface.border, lineWidth: Theme.Stroke.hairline)
        )
    }

    /// The section-header type used above tables, in cards and in inspectors:
    /// uppercased, tracked, semibold and secondary. Screens apply this instead
    /// of rebuilding the same four modifiers.
    func appSectionLabel() -> some View {
        font(Theme.Typography.sectionLabel)
            .foregroundColor(.secondary)
            .textCase(.uppercase)
            .tracking(Theme.Tracking.sectionLabel)
    }
}
