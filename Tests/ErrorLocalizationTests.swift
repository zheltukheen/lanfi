import XCTest

@MainActor
final class ErrorLocalizationTests: XCTestCase {
    func testPingValidationErrorsUseLocalizedTemplates() {
        let model = PingToolModel()
        model.host = ""
        model.run()
        XCTAssertEqual(
            model.errorMessage, String(localized: "Enter a host name or address."))

        model.host = "example.com"
        model.transport = .tcp
        model.portText = "0"
        model.run()
        XCTAssertEqual(
            model.errorMessage, String(localized: "Enter a TCP port between 1 and 65535."))
    }
}
