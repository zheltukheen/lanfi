import Foundation

/// WCAG 2.2 relative-luminance contrast, and the measurement the palette is
/// held to.
///
/// LanFi paints meaning with colour — status, quality, band — so those colours
/// are read as text and as graphics, not decoration. WCAG asks 4.5:1 for body
/// text and 3:1 for large text and non-text graphics. The palette tables in
/// `AccessiblePalette` and `AccessibilityPalette` supply a light and a dark
/// step per role, and `samples()` measures each step on the surface it is
/// actually drawn on, including the 12% tint a status card paints behind it.
public enum ContrastAudit: Sendable {
    /// A colour with 8-bit channels, kept as doubles so blending and the
    /// luminance formula do not lose precision.
    public struct RGB: Equatable, Sendable {
        public let red: Double
        public let green: Double
        public let blue: Double

        public init(red: Double, green: Double, blue: Double) {
            self.red = red
            self.green = green
            self.blue = blue
        }

        public init(hex: UInt32) {
            self.init(
                red: Double((hex >> 16) & 0xFF),
                green: Double((hex >> 8) & 0xFF),
                blue: Double(hex & 0xFF))
        }

        public var hex: String {
            String(
                format: "#%02X%02X%02X", Int(red.rounded()), Int(green.rounded()),
                Int(blue.rounded()))
        }

        /// `amount` of `other` mixed in, 0…1.
        public func mixed(with other: RGB, amount: Double) -> RGB {
            RGB(
                red: red + (other.red - red) * amount,
                green: green + (other.green - green) * amount,
                blue: blue + (other.blue - blue) * amount)
        }
    }

    /// The light and dark steps of one semantic colour.
    public struct Tone: Sendable {
        public let light: RGB
        public let dark: RGB

        public func color(dark isDark: Bool) -> RGB { isDark ? dark : light }
    }

    /// WCAG 2.2 minimum contrast per text category.
    public enum Target: Sendable {
        case text
        case largeText
        case graphics

        public var minimum: Double {
            switch self {
            case .text: return 4.5
            case .largeText, .graphics: return 3
            }
        }
    }

    /// One measurement: a foreground on a background, with the bar it must
    /// clear.
    public struct Sample: Sendable {
        public let name: String
        public let foreground: RGB
        public let background: RGB
        public let target: Target

        public var ratio: Double { ContrastAudit.ratio(foreground, background) }
        public var passes: Bool { ratio >= target.minimum }
    }

    // MARK: - Measurement

    /// WCAG 2.2 relative luminance: sRGB channels linearised, then weighted.
    public static func relativeLuminance(_ color: RGB) -> Double {
        func linear(_ channel: Double) -> Double {
            let value = channel / 255
            return value <= 0.03928
                ? value / 12.92
                : pow((value + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(color.red) + 0.7152 * linear(color.green) + 0.0722 * linear(color.blue)
    }

    /// `(lighter + 0.05) / (darker + 0.05)`, 1…21.
    public static func ratio(_ first: RGB, _ second: RGB) -> Double {
        let a = relativeLuminance(first)
        let b = relativeLuminance(second)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    /// `color` at `alpha` composited over `background`: what a tint fill is.
    public static func blended(_ color: RGB, over background: RGB, alpha: Double) -> RGB {
        color.mixed(with: background, amount: 1 - alpha)
    }
}
