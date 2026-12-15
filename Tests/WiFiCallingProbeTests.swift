import LanFiCore
import XCTest

final class WiFiCallingProbeTests: XCTestCase {
    func testLocalhostResolves() async {
        let result = await WiFiCallingProbe.resolve(host: "localhost", timeoutSeconds: 3)
        XCTAssertTrue(result.resolved, result.error ?? "no addresses")
        XCTAssertFalse(result.addresses.isEmpty)
    }
}
