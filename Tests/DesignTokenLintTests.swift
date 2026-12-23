import XCTest

/// A lint that a unit test can enforce: `Views/` may not hard-code a corner
/// radius or a translucent colour fill, because those numbers are what drifted
/// between the toolkit, the Wi-Fi workspace and Settings before `Theme` existed.
///
/// `Views/Theme.swift` is the one file allowed to name numbers — that is where
/// the tokens live. Anything else in `Views/` must go through `DesignToken`.
final class DesignTokenLintTests: XCTestCase {
    private static let tokenFile = "Theme.swift"

    /// A literal radius: `.cornerRadius(8)`. `Theme.Radius.card` and
    /// `DesignToken.Radius.badge` are fine, and so is Charts' own CGFloat use
    /// when it reads a token.
    private static let literalRadius = try! NSRegularExpression(
        pattern: #"\.cornerRadius\(\s*[0-9]"#)
    /// A translucent colour written as a literal: `Color.orange.opacity(0.08)`,
    /// `AppPalette.warning.opacity(0.08)`. A dynamic tint such as
    /// `color.opacity(0.06)` is not flagged: the colour comes from data, not
    /// from a role.
    private static let literalFill = try! NSRegularExpression(
        pattern: #"(Color\.[A-Za-z]+|AppPalette\.[A-Za-z]+)\.opacity\(\s*0\.0[0-9]"#)
    /// A gap or an inset written as a meaning: `.padding(12)`, `spacing: 6`.
    /// `spacing: 0` is allowed — a zero gap is a layout statement, not a step.
    private static let literalSpacing = try! NSRegularExpression(
        pattern: #"(\.padding\(\s*[0-9]|\.padding\(\.[a-z]+\s*,\s*[0-9]|spacing:\s*(?!0\b)[0-9])"#)
    /// A status dot drawn as a square: `.frame(width: 8, height: 8)`. The same
    /// dot was 6, 7, 8 and 9 pt before `Layout.statusDot`.
    private static let literalDot = try! NSRegularExpression(
        pattern: #"\.frame\(width:\s*[5-9]\s*,\s*height:\s*[5-9]\s*\)"#)
    /// A leading glyph slot or a legend swatch drawn as a number:
    /// `.frame(width: 18)`. Rows used 14, 16 and 18 pt for the same slot.
    private static let literalSlot = try! NSRegularExpression(
        pattern: #"\.frame\(width:\s*(14|16|18)\b"#)
    /// A control width written as a number: `.frame(width: 150)`. Pickers and
    /// short fields used 100, 140, 150 and 160 pt for four roles that the
    /// token set already names.
    private static let literalControlWidth = try! NSRegularExpression(
        pattern: #"\.frame\(width:\s*(100|140|150|160)\b"#)
    /// A hairline or an emphasised stroke written as a number: `lineWidth: 1`,
    /// `lineWidth: 1.5`. Charts, maps and dividers each picked one of the two,
    /// so an emphasised line could be thinner than the hairline beside it.
    /// Finer steps (0.5, 1.2, 1.6, 2, 2.5) are per-chart tuning and stay.
    private static let literalStrokeWidth = try! NSRegularExpression(
        pattern: #"lineWidth:\s*1(\.5)?(?![\.\d])"#)
    /// Letterspacing on an uppercased label: `.tracking(0.5)`. Section headers
    /// used 0.4, 0.5 and 0.6 for the same role.
    private static let literalTracking = try! NSRegularExpression(
        pattern: #"\.tracking\(\s*0\."#)
    /// A grid gap written as a number: `horizontalSpacing: 10`.
    private static let literalGridSpacing = try! NSRegularExpression(
        pattern: #"(horizontalSpacing|verticalSpacing):\s*[0-9]"#)
    /// A heading drawn as `title3.bold()`. Sheets and result cards used it in
    /// 27 places before the role became `Theme.Typography.heading`.
    private static let literalHeading = try! NSRegularExpression(
        pattern: #"title3\.bold\(\)"#)
    /// A large text style written at the call site. Title styles are roles
    /// (`pageTitle`, `heading`, `leadingGlyph`), not sizes a screen picks.
    private static let literalTitleFont = try! NSRegularExpression(
        pattern: #"\.font\(\.(title|largeTitle)\b"#)
    /// A text-style system font written at the call site. Machine output at
    /// caption size is `Theme.Typography.codeCaption(_Small)`; point sizes
    /// are already banned by `literalSystemFont`.
    private static let literalTextStyleFont = try! NSRegularExpression(
        pattern: #"\.font\(\.system\(\."#)
    /// A check that a second screen re-decides a colour the palette already
    /// names: a band mapped to warning/info by hand instead of
    /// `AppPalette.band`, or a severity mapped by hand instead of
    /// `IssueSeverity.color`.
    private static let handRolledRoleColour = try! NSRegularExpression(
        pattern: #"case \.band24: return AppPalette\.warning"#)

    /// An empty state's explanation width written as a number. The screens used
    /// 420, 460 and 480 pt for the same paragraph; the token is
    /// `Layout.emptyStateMessageWidth`.
    private static let literalEmptyStateWidth = try! NSRegularExpression(
        pattern: #"maxWidth:\s*(420|460|480)\b"#)
    /// A status colour written as a system hue: `.foregroundColor(.orange)` or
    /// `NSColor.systemGreen`. Those hues are not what `ContrastAuditTests`
    /// measures and do not follow the colour-blind-safe palette.
    private static let literalStatusColour = try! NSRegularExpression(
        pattern:
            #"(foregroundColor\(\.(orange|red|green|blue|yellow|pink|purple)\b|NSColor\.system(Green|Red|Orange|Yellow|Blue|Mint))"#
    )
    /// A card title drawn as `.headline` at the call site. 64 titles in 42
    /// files picked it directly; the role is `Theme.Typography.cardTitle`.
    private static let literalCardTitle = try! NSRegularExpression(
        pattern: #"\.font\(\.headline\)"#)
    /// A toolkit screen that builds its own top strip instead of using
    /// `ToolkitHeaderBar` (title, actions, one height, one divider).
    private static let privateToolkitHeader = try! NSRegularExpression(
        pattern: #"private (var|func) header\b"#)
    /// A hand-built search field: the magnifier glyph next to a plain text
    /// field. Only `AppSearchField` may draw it.
    private static let handBuiltSearchField = try! NSRegularExpression(
        pattern: #"Image\(systemName: \"magnifyingglass\"\)"#)
    /// A type size written at the call site. Badges, metrics and glyphs had
    /// their own numbers; a role belongs in `Theme.Typography`.
    private static let literalSystemFont = try! NSRegularExpression(
        pattern: #"\.font\(\.system\(size: "#)
    /// A callout font written at the call site: `.font(.callout)`. A list row
    /// title, a search field and a help paragraph all picked the same step;
    /// the role is `Theme.Typography.bodyText`.
    private static let literalBodyFont = try! NSRegularExpression(
        pattern: #"\.font\(\.callout\)"#)
    /// A semibold caption written at the call site: a banner title, a card
    /// header. The role is `Theme.Typography.captionEmphasis`.
    private static let literalCaptionEmphasis = try! NSRegularExpression(
        pattern: #"\.font\(\.caption\.weight\(\.semibold\)\)"#)
    /// A system fill colour named directly instead of through `Theme.Surface`:
    /// `Color(nsColor: .windowBackgroundColor)`, `.controlBackgroundColor`,
    /// `.textBackgroundColor`. Theme.swift names them once.
    private static let literalSystemFill = try! NSRegularExpression(
        pattern:
            #"Color\(nsColor: \.(windowBackgroundColor|controlBackgroundColor|textBackgroundColor)\)"#
    )

    func testViewsUseRadiusTokens() throws {
        let offenders = try scan(Self.literalRadius)
        XCTAssertTrue(
            offenders.isEmpty,
            "Hard-coded corner radii in Views/ — use Theme.Radius (badge/control/card/sheet):\n"
                + offenders.joined(separator: "\n"))
    }

    func testViewsUseSurfaceTokensForTranslucentFills() throws {
        let offenders = try scan(Self.literalFill)
        XCTAssertTrue(
            offenders.isEmpty,
            "Hard-coded translucent fills in Views/ — use DesignToken.Surface (subtleFill, accentFill, warningFill, dangerFill, cardStroke):\n"
                + offenders.joined(separator: "\n"))
    }

    func testViewsUseSpacingTokens() throws {
        let offenders = try scan(Self.literalSpacing)
        XCTAssertTrue(
            offenders.isEmpty,
            "Hard-coded gaps and insets in Views/ — use Theme.Spacing (hairline…section) or Layout.contentPadding:\n"
                + offenders.joined(separator: "\n"))
    }

    func testViewsUseTheStatusDotToken() throws {
        let offenders = try scan(Self.literalDot)
        XCTAssertTrue(
            offenders.isEmpty,
            "A small square frame in Views/ — a status dot is Layout.statusDot:\n"
                + offenders.joined(separator: "\n"))
    }

    func testViewsUseControlWidthTokens() throws {
        let offenders = try scan(Self.literalControlWidth)
        XCTAssertTrue(
            offenders.isEmpty,
            "A 100/140/150/160 pt control in Views/ — use Layout.controlWidthSmall/controlWidthMedium/controlWidthComfortable:\n"
                + offenders.joined(separator: "\n"))
    }

    func testViewsUseStrokeTokens() throws {
        let offenders = try scan(Self.literalStrokeWidth)
        XCTAssertTrue(
            offenders.isEmpty,
            "A 1/1.5 pt stroke in Views/ — use Theme.Stroke.hairline/emphasis:\n"
                + offenders.joined(separator: "\n"))
    }

    func testViewsUseTrackingTokens() throws {
        let offenders = try scan(Self.literalTracking)
        XCTAssertTrue(
            offenders.isEmpty,
            "Hard-coded letterspacing in Views/ — use Theme.Tracking (sectionLabel/badge):\n"
                + offenders.joined(separator: "\n"))
    }

    func testViewsUseGridSpacingTokens() throws {
        let offenders = try scan(Self.literalGridSpacing)
        XCTAssertTrue(
            offenders.isEmpty,
            "A numeric grid gap in Views/ — use Theme.Spacing:\n"
                + offenders.joined(separator: "\n"))
    }

    func testViewsUseSlotTokens() throws {
        let offenders = try scan(Self.literalSlot)
        XCTAssertTrue(
            offenders.isEmpty,
            "A 14/16/18 pt slot in Views/ — use Layout.rowIconSlot, Layout.legendSwatchWidth/Height:\n"
                + offenders.joined(separator: "\n"))
    }

    func testViewsUseTheHeadingToken() throws {
        let offenders = try scan(Self.literalHeading)
        XCTAssertTrue(
            offenders.isEmpty,
            "A literal title3.bold() in Views/ — use Theme.Typography.heading (sheets and result cards) or ResultHeader/AppSheetHeader:\n"
                + offenders.joined(separator: "\n"))
    }

    func testViewsUseTypographyRoles() throws {
        let offenders = try scan(Self.literalSystemFont)
        XCTAssertTrue(
            offenders.isEmpty,
            "A literal .font(.system(size:)) in Views/ — use Theme.Typography (metric, badge, code, glyph roles):\n"
                + offenders.joined(separator: "\n"))
    }

    func testViewsUseTheBodyTextRole() throws {
        let offenders = try scan(Self.literalBodyFont)
        XCTAssertTrue(
            offenders.isEmpty,
            "A literal .font(.callout) in Views/ — use Theme.Typography.bodyText:\n"
                + offenders.joined(separator: "\n"))
    }

    func testViewsUseTheCaptionEmphasisRole() throws {
        let offenders = try scan(Self.literalCaptionEmphasis)
        XCTAssertTrue(
            offenders.isEmpty,
            "A literal .font(.caption.weight(.semibold)) in Views/ — use Theme.Typography.captionEmphasis:\n"
                + offenders.joined(separator: "\n"))
    }

    func testViewsUseSurfaceTokensForSystemFills() throws {
        let offenders = try scan(Self.literalSystemFill)
        XCTAssertTrue(
            offenders.isEmpty,
            "A system fill colour in Views/ — use Theme.Surface.window/panel/card:\n"
                + offenders.joined(separator: "\n"))
    }

    func testViewsUseTheSearchField() throws {
        let offenders = try scan(Self.handBuiltSearchField, ignoringFiles: ["AppControls.swift"])
        XCTAssertTrue(
            offenders.isEmpty,
            "A hand-built search field in Views/ — use AppSearchField(placeholder:text:focus:isCompact:onSubmit:):\n"
                + offenders.joined(separator: "\n"))
    }

    func testToolkitScreensUseTheHeaderBar() throws {
        let offenders = try scan(Self.privateToolkitHeader, subdirectory: "Toolkit")
        XCTAssertTrue(
            offenders.isEmpty,
            "A toolkit screen builds its own header strip — use ToolkitHeaderBar(title:subtitle:content:trailing:):\n"
                + offenders.joined(separator: "\n"))
    }

    func testViewsUseTheCardTitleRole() throws {
        let offenders = try scan(Self.literalCardTitle)
        XCTAssertTrue(
            offenders.isEmpty,
            "A literal .font(.headline) in Views/ — use Theme.Typography.cardTitle (cards) or heading (sheets/result headers):\n"
                + offenders.joined(separator: "\n"))
    }

    func testViewsUseThePaletteForStatusColours() throws {
        let offenders = try scan(Self.literalStatusColour)
        XCTAssertTrue(
            offenders.isEmpty,
            "A system status hue in Views/ — use AppPalette.ok/warning/danger/info (or a declared categorical table):\n"
                + offenders.joined(separator: "\n"))
    }

    func testViewsUseTheEmptyStateWidthToken() throws {
        let offenders = try scan(Self.literalEmptyStateWidth)
        XCTAssertTrue(
            offenders.isEmpty,
            "A 420/460/480 pt empty-state width in Views/ — use AppEmptyState or Layout.emptyStateMessageWidth:\n"
                + offenders.joined(separator: "\n"))
    }

    func testViewsUseTitleFontRoles() throws {
        let offenders = try scan(Self.literalTitleFont)
        XCTAssertTrue(
            offenders.isEmpty,
            "A literal title font in Views/ — use Theme.Typography.pageTitle (titles/numbers), heading (sheets), leadingGlyph/leadingGlyphLarge (icons):\n"
                + offenders.joined(separator: "\n"))
    }

    func testViewsUseCodeCaptionForMachineOutput() throws {
        let offenders = try scan(Self.literalTextStyleFont)
        XCTAssertTrue(
            offenders.isEmpty,
            "A literal text-style system font in Views/ — use Theme.Typography.codeCaption/codeCaptionSmall:\n"
                + offenders.joined(separator: "\n"))
    }

    func testViewsReusePaletteRolesForBandAndSeverityColours() throws {
        let offenders = try scan(Self.handRolledRoleColour)
        XCTAssertTrue(
            offenders.isEmpty,
            "A hand-mapped band colour in Views/ — use AppPalette.band(band) (severity: IssueSeverity.color):\n"
                + offenders.joined(separator: "\n"))
    }

    // MARK: - Scanning

    private func scan(
        _ expression: NSRegularExpression,
        subdirectory: String = "",
        ignoringFiles: [String] = []
    ) throws -> [String] {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let views = root.appendingPathComponent("Views")
        let directory = subdirectory.isEmpty ? views : views.appendingPathComponent(subdirectory)
        let files = try FileManager.default.subpathsOfDirectory(atPath: directory.path)
            .filter {
                $0.hasSuffix(".swift") && !$0.hasSuffix(Self.tokenFile)
                    && !ignoringFiles.contains($0)
            }
            .sorted()

        var offenders: [String] = []
        for file in files {
            let url = directory.appendingPathComponent(file)
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
            let lines = text.components(separatedBy: .newlines)
            for (index, line) in lines.enumerated() {
                let range = NSRange(line.startIndex..<line.endIndex, in: line)
                if expression.firstMatch(in: line, range: range) != nil {
                    offenders.append("Views/\(file):\(index + 1): \(line.trimmingCharacters(in: .whitespaces))")
                }
            }
        }
        return offenders
    }
}
