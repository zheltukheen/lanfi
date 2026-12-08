import LanFiCore
import XCTest

final class HeatPaletteTests: XCTestCase {
    func testRangeEndpoints() {
        let weak = HeatPalette.rgb(-90)
        XCTAssertEqual(weak.r, 0.85, accuracy: 0.01)
        XCTAssertEqual(weak.g, 0.16, accuracy: 0.01)
        let strong = HeatPalette.rgb(-40)
        XCTAssertEqual(strong.g, 0.85, accuracy: 0.01)
        XCTAssertEqual(strong.b, 0.35, accuracy: 0.01)
    }

    func testMidpointIsYellowish() {
        let mid = HeatPalette.rgb(-65.0)
        XCTAssertGreaterThan(mid.r, 0.9)
        XCTAssertGreaterThan(mid.g, 0.8)
        XCTAssertLessThan(mid.b, 0.2)
    }

    func testValuesClampOutsideRange() {
        let low = HeatPalette.rgb(-120)
        let lowRef = HeatPalette.rgb(-90)
        XCTAssertEqual(low.r, lowRef.r, accuracy: 0.0001)
        XCTAssertEqual(low.g, lowRef.g, accuracy: 0.0001)
        XCTAssertEqual(low.b, lowRef.b, accuracy: 0.0001)
        let high = HeatPalette.rgb(-20)
        let highRef = HeatPalette.rgb(-40)
        XCTAssertEqual(high.r, highRef.r, accuracy: 0.0001)
        XCTAssertEqual(high.g, highRef.g, accuracy: 0.0001)
        XCTAssertEqual(high.b, highRef.b, accuracy: 0.0001)
    }

    func testMeasuredScaleUsesTheSurveyRange() {
        let values = [-82, -80, -78, -70, -66, -60, -58, -56, -54, -52]
        let scale = HeatPalette.measured(values)
        XCTAssertTrue(scale.isMeasured)
        XCTAssertGreaterThan(scale.lower, -90)
        XCTAssertLessThan(scale.upper, -40)
        XCTAssertGreaterThanOrEqual(scale.span, 10)
        // Endpoints of the measured scale are the ramp endpoints.
        let weak = HeatPalette.rgb(scale.lower, scale: scale)
        let strong = HeatPalette.rgb(scale.upper, scale: scale)
        XCTAssertEqual(weak.r, 0.85, accuracy: 0.01)
        XCTAssertEqual(strong.g, 0.85, accuracy: 0.01)
    }

    func testMeasuredScaleNeedsEnoughValues() {
        XCTAssertEqual(HeatPalette.measured([-70, -60]), .standard)
        XCTAssertEqual(HeatPalette.measured([]), .standard)
    }

    func testMeasuredScaleWidensAndClamps() {
        // Six readings within 2 dB still get a readable span.
        let narrow = HeatPalette.measured([-61, -60, -60, -60, -60, -59])
        XCTAssertGreaterThanOrEqual(narrow.span, 10)

        let veryStrong = HeatPalette.measured([-30, -29, -28, -27, -26, -25])
        XCTAssertLessThanOrEqual(veryStrong.upper, -20)

        let veryWeak = HeatPalette.measured([-120, -110, -100, -95, -92, -90])
        XCTAssertGreaterThanOrEqual(veryWeak.lower, -100)
    }

    func testReversedRampStillReadsBadToGood() {
        let weak = HeatPalette.rgb(-90)
        let strong = HeatPalette.rgb(-40)
        let reversedStrong = HeatPalette.rgb(-40, reversed: true)
        let reversedWeak = HeatPalette.rgb(-90, reversed: true)
        XCTAssertEqual(reversedStrong.r, weak.r, accuracy: 0.01)
        XCTAssertEqual(reversedStrong.g, weak.g, accuracy: 0.01)
        XCTAssertEqual(reversedWeak.r, strong.r, accuracy: 0.01)
        XCTAssertEqual(reversedWeak.g, strong.g, accuracy: 0.01)
    }

    func testWindowCentresOnTheReadings() {
        XCTAssertEqual(
            HeatPalette.window([20, 30], minimumSpan: 50),
            HeatPalette.Scale(lower: 0, upper: 50))
        XCTAssertEqual(
            HeatPalette.window([-70], minimumSpan: 20),
            HeatPalette.Scale(lower: -80, upper: -60))
        XCTAssertNil(HeatPalette.window([], minimumSpan: 10))
    }

    func testGradientStopsFollowTheDirection() {
        XCTAssertEqual(HeatPalette.gradientStops(count: 5).first, 0)
        XCTAssertEqual(HeatPalette.gradientStops(count: 5).last, 1)
        XCTAssertEqual(HeatPalette.gradientStops(count: 5, reversed: true).first, 1)
        XCTAssertEqual(HeatPalette.gradientStops(count: 5, reversed: true).last, 0)
    }

    func testColorBlindRampIsDistinctAndMonotonicInLuminance() {
        let standard = HeatPalette.interpolate(t: 0.5)
        AccessibilityPalette.setEnabled(true)
        defer { AccessibilityPalette.setEnabled(false) }
        let safe = HeatPalette.interpolate(t: 0.5)
        XCTAssertNotEqual(safe.r, standard.r)

        var previous = -1.0
        for step in 0...10 {
            let rgb = HeatPalette.interpolate(t: Double(step) / 10)
            let luminance = 0.2126 * rgb.r + 0.7152 * rgb.g + 0.0722 * rgb.b
            XCTAssertGreaterThan(luminance, previous, "luminance must only increase")
            previous = luminance
        }
    }

    func testMonotonicGreenChannel() {
        var previous = -Double.greatestFiniteMagnitude
        for rssi in stride(from: -90.0, through: -40.0, by: 5.0) {
            let green = HeatPalette.rgb(rssi).g
            XCTAssertGreaterThanOrEqual(green, previous)
            previous = green
        }
    }
}
