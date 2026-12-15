import XCTest
@testable import LanFiCore

/// G16: the display pattern substitutes the values it knows, keeps a literal
/// percent working and makes a typo visible instead of silent.
final class MenuBarTemplateTests: XCTestCase {
    private let values: [Character: String] = [
        "N": "Home", "C": "44", "W": "80", "B": "5GHz", "S": "-61 dBm", "Q": "78",
    ]

    func testPatternRendersTokensAndKeepsTheRest() {
        XCTAssertEqual(
            MenuBarTemplate.render("%N | Ch %C@%W MHz", values: values),
            "Home | Ch 44@80 MHz")
        XCTAssertEqual(MenuBarTemplate.render("%B %S", values: values), "5GHz -61 dBm")
    }

    func testLiteralPercentAndUnknownTokens() {
        XCTAssertEqual(MenuBarTemplate.render("100%% %N", values: values), "100% Home")
        XCTAssertEqual(MenuBarTemplate.render("%N %Z", values: values), "Home ?")
        XCTAssertEqual(MenuBarTemplate.unknownTokens(in: "%N %Z %Y %C"), ["Z", "Y"])
        XCTAssertEqual(MenuBarTemplate.unknownTokens(in: "100%% %N"), [])
    }

    func testMissingValueShowsADash() {
        XCTAssertEqual(MenuBarTemplate.render("%T", values: values), "—")
        XCTAssertEqual(MenuBarTemplate.render("plain", values: values), "plain")
    }
}
