import XCTest

final class SingleInstanceGuardTests: XCTestCase {
    func testEscapeHatchSkipsActivation() {
        XCTAssertFalse(
            SingleInstanceGuard.activateExistingInstance(
                bundleIdentifier: "ru.zheltukheen.LanFi",
                processIdentifier: 1,
                environment: [SingleInstanceGuard.allowMultipleKey: "1"]))
    }

    func testMissingBundleIdentifierDoesNothing() {
        XCTAssertFalse(
            SingleInstanceGuard.activateExistingInstance(
                bundleIdentifier: nil, processIdentifier: 1, environment: [:]))
        XCTAssertFalse(
            SingleInstanceGuard.activateExistingInstance(
                bundleIdentifier: "", processIdentifier: 1, environment: [:]))
    }

    func testUnknownBundleIdentifierDoesNothing() {
        XCTAssertFalse(
            SingleInstanceGuard.activateExistingInstance(
                bundleIdentifier: "ru.zheltukheen.LanFi.tests.\(UUID().uuidString)",
                processIdentifier: 1,
                environment: [:]))
    }
}
