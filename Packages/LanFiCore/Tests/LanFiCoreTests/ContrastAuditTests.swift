import XCTest
import LanFiCore

final class ContrastAuditTests: XCTestCase {
    /// The formula itself: black on white is the maximum 21:1, and the
    /// sRGB linearisation is what makes mid grey land near 4:1 rather than the
    /// naive 2.1:1 a raw channel average would give.
    func testKnownRatios() {
        let white = ContrastAudit.RGB(hex: 0xFFFFFF)
        let black = ContrastAudit.RGB(hex: 0x000000)
        XCTAssertEqual(ContrastAudit.ratio(white, black), 21, accuracy: 0.01)
        XCTAssertEqual(ContrastAudit.ratio(white, white), 1, accuracy: 0.001)
        XCTAssertEqual(ContrastAudit.ratio(ContrastAudit.RGB(hex: 0x767676), white), 4.54, accuracy: 0.02)
    }

    func testBlendingMovesTowardsTheBackground() {
        let white = ContrastAudit.RGB(hex: 0xFFFFFF)
        let red = ContrastAudit.RGB(hex: 0xFF0000)
        let quarter = ContrastAudit.blended(red, over: white, alpha: 0.25)
        XCTAssertEqual(quarter.red, 255, accuracy: 0.001)
        XCTAssertEqual(quarter.green, 191.25, accuracy: 0.001)
        XCTAssertEqual(ContrastAudit.blended(red, over: white, alpha: 0), white)
    }

    func testHexRoundTrips() {
        XCTAssertEqual(ContrastAudit.RGB(hex: 0x0A6E60).hex, "#0A6E60")
    }

    /// The audit. Every standard role, in both appearances, as text on the card
    /// and on the tint that card paints under it.
    func testStandardPaletteMeetsWCAGTextContrast() {
        let failures = AccessiblePalette.samples().filter { !$0.passes }
        XCTAssertTrue(
            failures.isEmpty,
            failures.map { "\($0.name) is \(String(format: "%.2f", $0.ratio)):1" }
                .joined(separator: "\n"))
    }

    /// The colour-blind palette is a legibility feature, so it may not trade
    /// contrast for hue separation — the published Okabe–Ito steps fail as
    /// text on a light card, which is why each has a darkened light step.
    func testColourBlindPaletteMeetsWCAGTextContrast() {
        let failures = AccessibilityPalette.samples().filter { !$0.passes }
        XCTAssertTrue(
            failures.isEmpty,
            failures.map { "\($0.name) is \(String(format: "%.2f", $0.ratio)):1" }
                .joined(separator: "\n"))
    }

    func testLightAndDarkStepsAreDifferent() {
        for role in AccessibilityPalette.Role.allCases {
            let tone = AccessiblePalette.tone(role)
            XCTAssertNotEqual(tone.light, tone.dark, "\(role) reuses one step in both appearances")
        }
    }
}
