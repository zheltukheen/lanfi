import XCTest

final class WiFiCallingTests: XCTestCase {
    func testHostFollowsThe3GPPForm() {
        let carrier = WiFiCallingCarrier(name: "Telekom", country: "DE", mcc: "262", mnc: "01")
        XCTAssertEqual(
            carrier.epdgHost, "epdg.epc.mnc001.mcc262.pub.3gppnetwork.org")
        XCTAssertEqual(
            carrier.operatorHost, "epdg.epc.mnc01.mcc262.pub.3gppnetwork.org")
        XCTAssertEqual(carrier.hosts.count, 2)
    }

    func testThreeDigitMNCDoesNotDuplicateTheHost() {
        let carrier = WiFiCallingCarrier(name: "Verizon", country: "US", mcc: "310", mnc: "012")
        XCTAssertEqual(carrier.hosts, ["epdg.epc.mnc012.mcc310.pub.3gppnetwork.org"])
        XCTAssertEqual(WiFiCallingCarrier.paddedMNC("012"), "012")
        XCTAssertEqual(WiFiCallingCarrier.paddedMNC("7"), "007")
    }

    func testMCCAndMNCValidation() {
        XCTAssertTrue(WiFiCallingCarrier.isValid(mcc: "262", mnc: "01"))
        XCTAssertTrue(WiFiCallingCarrier.isValid(mcc: "310", mnc: "012"))
        XCTAssertFalse(WiFiCallingCarrier.isValid(mcc: "26", mnc: "01"))
        XCTAssertFalse(WiFiCallingCarrier.isValid(mcc: "262", mnc: "1"))
        XCTAssertFalse(WiFiCallingCarrier.isValid(mcc: "262", mnc: "0001"))
        XCTAssertFalse(WiFiCallingCarrier.isValid(mcc: "26a", mnc: "01"))
        XCTAssertFalse(WiFiCallingCarrier.isValid(mcc: "262", mnc: "0a"))
    }

    func testPresetsAreUniqueAndWellFormed() {
        let ids = Set(WiFiCallingCarrier.presets.map(\.id))
        XCTAssertEqual(ids.count, WiFiCallingCarrier.presets.count)
        for preset in WiFiCallingCarrier.presets {
            XCTAssertTrue(
                WiFiCallingCarrier.isValid(mcc: preset.mcc, mnc: preset.mnc), preset.label)
            XCTAssertTrue(preset.epdgHost.hasSuffix(".pub.3gppnetwork.org"))
        }
    }

    func testLocalhostResolves() async {
        let result = await WiFiCallingProbe.resolve(host: "localhost", timeoutSeconds: 3)
        XCTAssertTrue(result.resolved, result.error ?? "no addresses")
        XCTAssertFalse(result.addresses.isEmpty)
    }
}
