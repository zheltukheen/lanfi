import LanFiCore
import Foundation

/// Colour-blind-safe replacements for the semantic roles that carry meaning
/// (quality, status, band). Standard mode keeps the system colours; the safe
/// mode uses five Okabe–Ito hues, which stay distinguishable for the common
/// red–green and blue–yellow deficiencies.
///
/// The flag is cached rather than read from `UserDefaults` on every call:
/// `AppPalette` resolves a colour while drawing each table cell and chart
/// segment, and a defaults lookup there costs a plist round trip per cell.
/// The settings toggle writes through `setEnabled(_:)` before the window
/// redraws, so the cached value is never stale on screen.
public enum AccessibilityPalette: Sendable {
    public static let colorBlindSafeKey = AppSettingsKey.colorBlindSafe.rawValue

    public enum Role: CaseIterable, Sendable {
        case success
        case warning
        case danger
        case info
        case excellent
        case good
        case fair
        case poor
        case band24
        case band5
        case band6
    }

    // Every role resolves to one of five Okabe–Ito hues; only the meaning
    // picks the hue, so a new role cannot invent a sixth colour by accident.
    //
    // The hues as published are meant for print and for large fills: as text
    // on a card, amber (2.1:1), sky (2.2:1), vermillion (4.0:1) and magenta
    // (2.9:1) all miss WCAG AA. Each hue therefore has a darkened light step
    // and a lightened dark step, and `ContrastAuditTests` measures both.
    public static func tone(for role: Role) -> ContrastAudit.Tone {
        switch role {
        case .success, .excellent, .band5, .info: return blue
        case .good: return sky
        case .warning, .fair, .band24: return amber
        case .danger, .poor: return vermillion
        case .band6: return magenta
        }
    }

    /// The saturated step, for fills and bars on either appearance.
    public static func safeColor(for role: Role) -> ContrastAudit.RGB {
        tone(for: role).dark
    }

    private static let blue = ContrastAudit.Tone(
        light: .init(hex: 0x006FAD), dark: .init(hex: 0x4A9BC8))
    private static let sky = ContrastAudit.Tone(
        light: .init(hex: 0x357090), dark: .init(hex: 0x56B4E9))
    private static let amber = ContrastAudit.Tone(
        light: .init(hex: 0x8C6100), dark: .init(hex: 0xE69F00))
    private static let vermillion = ContrastAudit.Tone(
        light: .init(hex: 0xAF4D00), dark: .init(hex: 0xDC792B))
    private static let magenta = ContrastAudit.Tone(
        light: .init(hex: 0x935778), dark: .init(hex: 0xCC79A7))

    /// Seeded from the standard domain, so a launch argument
    /// (`-LanFi.colorBlindSafe YES`) is honoured before the first window draws.
    nonisolated(unsafe) public private(set) static var isEnabled = UserDefaults.standard.bool(forKey: colorBlindSafeKey)

    public static func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
    }

    public static func reload(from defaults: UserDefaults = .standard) {
        isEnabled = defaults.bool(forKey: colorBlindSafeKey)
    }

    /// The colour-blind palette held to the same WCAG floor as the standard
    /// one, so switching palettes never costs legibility.
    public static func samples() -> [ContrastAudit.Sample] {
        var samples: [ContrastAudit.Sample] = []
        for role in Role.allCases {
            let tone = tone(for: role)
            for (appearance, card) in [
                ("light", AccessiblePalette.cardLight), ("dark", AccessiblePalette.cardDark),
            ] {
                let isDark = appearance == "dark"
                samples.append(
                    ContrastAudit.Sample(
                        name: "safe \(role) \(appearance) on card",
                        foreground: tone.color(dark: isDark), background: card, target: .text))
                let tint = ContrastAudit.blended(
                    tone.color(dark: isDark), over: card, alpha: AccessiblePalette.tintAlpha)
                samples.append(
                    ContrastAudit.Sample(
                        name: "safe \(role) \(appearance) on tint",
                        foreground: tone.color(dark: isDark), background: tint, target: .text))
            }
        }
        return samples
    }
}
