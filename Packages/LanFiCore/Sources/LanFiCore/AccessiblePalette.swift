import Foundation

/// The standard palette as measured RGB, one step per appearance.
///
/// The system accents (`systemGreen`, `systemOrange`, `systemRed`) are tuned
/// for large glyphs and fills; as 11–12 pt text on a card they land between
/// 2.0:1 and 3.9:1, i.e. below WCAG AA. Each role therefore has a deliberately
/// darkened light step and a lightened dark step that keep the hue but clear
/// 4.5:1 on the card surface and on the 12% tint a status card paints under
/// its text. `ContrastAuditTests` measures every entry, so a new role or a
/// "nicer" hex cannot quietly break the floor.
public enum AccessiblePalette: Sendable {
    /// Card surfaces the roles are read on. Light is `textBackgroundColor`
    /// white; dark is the measured `textBackgroundColor` of the dark
    /// appearance (#1E1E1E).
    public static let cardLight = ContrastAudit.RGB(hex: 0xFFFFFF)
    public static let cardDark = ContrastAudit.RGB(hex: 0x1E1E1E)
    /// `Theme.Surface.tintFill` strength.
    public static let tintAlpha = 0.12

    public static func tone(_ role: AccessibilityPalette.Role) -> ContrastAudit.Tone {
        switch role {
        case .success: return ContrastAudit.Tone(light: .init(hex: 0x176A2D), dark: .init(hex: 0x30D158))
        case .warning: return ContrastAudit.Tone(light: .init(hex: 0xA65000), dark: .init(hex: 0xFFB040))
        case .danger: return ContrastAudit.Tone(light: .init(hex: 0xC4121F), dark: .init(hex: 0xFF6961))
        case .info: return ContrastAudit.Tone(light: .init(hex: 0x0040DD), dark: .init(hex: 0x409CFF))
        case .excellent: return ContrastAudit.Tone(light: .init(hex: 0x167436), dark: .init(hex: 0x4CC46A))
        case .good: return ContrastAudit.Tone(light: .init(hex: 0x0E6B52), dark: .init(hex: 0x4FD1C5))
        case .fair: return ContrastAudit.Tone(light: .init(hex: 0xA65000), dark: .init(hex: 0xFFB040))
        case .poor: return ContrastAudit.Tone(light: .init(hex: 0xC4121F), dark: .init(hex: 0xFF6961))
        case .band24: return ContrastAudit.Tone(light: .init(hex: 0x0B63C5), dark: .init(hex: 0x5AA9FF))
        case .band5: return ContrastAudit.Tone(light: .init(hex: 0x7A3FBF), dark: .init(hex: 0xC08CFF))
        case .band6: return ContrastAudit.Tone(light: .init(hex: 0x0A6E60), dark: .init(hex: 0x4FD1C5))
        }
    }

    /// Each role on both card surfaces, and on the tint it paints behind its
    /// own text.
    public static func samples() -> [ContrastAudit.Sample] {
        var samples: [ContrastAudit.Sample] = []
        for role in AccessibilityPalette.Role.allCases {
            let tone = tone(role)
            for (appearance, card) in [("light", cardLight), ("dark", cardDark)] {
                samples.append(
                    ContrastAudit.Sample(
                        name: "standard \(role) \(appearance) on card",
                        foreground: tone.color(dark: appearance == "dark"),
                        background: card, target: .text))
                let tint = ContrastAudit.blended(
                    tone.color(dark: appearance == "dark"), over: card, alpha: tintAlpha)
                samples.append(
                    ContrastAudit.Sample(
                        name: "standard \(role) \(appearance) on tint",
                        foreground: tone.color(dark: appearance == "dark"),
                        background: tint, target: .text))
            }
        }
        return samples
    }
}
