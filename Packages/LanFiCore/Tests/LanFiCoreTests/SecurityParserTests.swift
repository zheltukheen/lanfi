import XCTest
import LanFiCore

final class SecurityParserTests: XCTestCase {
    func testWPA3TransitionAndPMF() throws {
        // RSN: version 1, group CCMP, 1 pairwise CCMP, AKMs PSK + SAE, MFPR.
        var bytes: [UInt8] = [1, 0]
        bytes += [0x00, 0x0F, 0xAC, 4]
        bytes += [1, 0, 0x00, 0x0F, 0xAC, 4]
        bytes += [2, 0, 0x00, 0x0F, 0xAC, 2, 0x00, 0x0F, 0xAC, 8]
        bytes += [0x40, 0x00]
        let ie: [UInt8] = [48, UInt8(bytes.count)] + bytes
        let info = try XCTUnwrap(SecurityParser.parse(Data(ie)))
        XCTAssertEqual(info.label, "WPA3 Transition")
        XCTAssertTrue(info.pmfRequired)
    }

    private func rsn(_ akms: [[UInt8]], pmfRequired: Bool) -> Data {
        var bytes: [UInt8] = [1, 0]
        bytes += [0x00, 0x0F, 0xAC, 4]
        bytes += [1, 0, 0x00, 0x0F, 0xAC, 4]
        bytes += [UInt8(akms.count), 0]
        for akm in akms { bytes += [0x00, 0x0F, 0xAC] + akm }
        bytes += pmfRequired ? [0x40, 0x00] : [0x00, 0x00]
        return Data([48, UInt8(bytes.count)] + bytes)
    }

    func testWPA3V4MixedPSKSAEAndEnterpriseOnOneBSS() throws {
        let info = try XCTUnwrap(
            SecurityParser.parse(rsn([[2], [8], [5]], pmfRequired: true)))
        XCTAssertEqual(info.label, "WPA3 Mixed (PSK + SAE + 802.1X)")
        XCTAssertTrue(info.isMixedMode)
    }

    func testWPA3EnterpriseTransitionWithoutPMF() throws {
        let info = try XCTUnwrap(
            SecurityParser.parse(rsn([[1], [5]], pmfRequired: false)))
        XCTAssertEqual(info.label, "WPA3 Enterprise Transition")
    }

    func testWPA3Enterprise192Bit() throws {
        let info = try XCTUnwrap(SecurityParser.parse(rsn([[12]], pmfRequired: true)))
        XCTAssertEqual(info.label, "WPA3 Enterprise 192-bit")
        XCTAssertTrue(info.hasEnterprise)
        XCTAssertFalse(info.isMixedMode)
    }

    func testWPA2Personal() throws {
        var bytes: [UInt8] = [1, 0]
        bytes += [0x00, 0x0F, 0xAC, 4]
        bytes += [1, 0, 0x00, 0x0F, 0xAC, 4]
        bytes += [1, 0, 0x00, 0x0F, 0xAC, 2]
        bytes += [0x00, 0x00]
        let ie: [UInt8] = [48, UInt8(bytes.count)] + bytes
        let info = try XCTUnwrap(SecurityParser.parse(Data(ie)))
        XCTAssertEqual(info.label, "WPA2 Personal")
    }
}
