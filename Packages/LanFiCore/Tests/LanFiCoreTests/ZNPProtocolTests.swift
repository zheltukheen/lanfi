import XCTest
import LanFiCore

final class ZNPProtocolTests: XCTestCase {
    func testPingFrameIsTheDocumentedBytes() {
        XCTAssertEqual(ZNPProtocol.ping().bytes, [0xFE, 0x00, 0x21, 0x01, 0x20])
    }

    func testChecksumIsXorOfTheBody() {
        XCTAssertEqual(ZNPProtocol.checksum([0x02, 0x61, 0x01, 0x11, 0x00]), 0x73)
    }

    func testDecodeRejectsABadCheckByte() {
        var bytes = ZNPProtocol.version().bytes
        bytes[bytes.count - 1] ^= 0xFF
        let (result, consumed) = ZNPProtocol.decode(bytes)
        XCTAssertEqual(result, .invalid)
        XCTAssertEqual(consumed, 1)
    }

    func testDecoderWaitsForTheRestOfAFrame() {
        let bytes = ZNPProtocol.deviceInfo().bytes
        let (result, consumed) = ZNPProtocol.decode(Array(bytes.prefix(3)))
        XCTAssertEqual(result, .incomplete)
        XCTAssertEqual(consumed, 0)
    }

    func testStreamParserReassemblesASplitFrame() {
        let frame = ZNPProtocol.Frame(
            subsystem: .sys, type: .response, command: 0x01, payload: [0x11, 0x00])
        var parser = ZNPProtocol.StreamParser()
        XCTAssertTrue(parser.append(Array(frame.bytes.prefix(3))).isEmpty)
        XCTAssertEqual(parser.append(Array(frame.bytes.dropFirst(3))), [frame])
    }

    func testStreamParserSkipsLeadingGarbage() {
        var parser = ZNPProtocol.StreamParser()
        let frames = parser.append([0x00, 0xAA] + ZNPProtocol.ping().bytes)
        XCTAssertEqual(frames, [ZNPProtocol.ping()])
    }

    func testVersionReadsMajorMinorAndMaintenance() {
        let version = ZNPProtocol.parseVersion([0x02, 0x02, 0x33, 0x00, 0x03])
        XCTAssertEqual(version?.display, "3.3.3")
        XCTAssertEqual(version?.product, 0x02)
        XCTAssertNil(ZNPProtocol.parseVersion([0x02, 0x02, 0x33]))
    }

    func testDeviceInfoReadsIEEEAndShortAddress() {
        let payload: [UInt8] = [
            0x00, 0x00, 0x12, 0x4B, 0x00, 0x1C, 0x2D, 0x3E, 0x4F, 0x34, 0x12, 0x01, 0x09, 0x00,
        ]
        let info = ZNPProtocol.parseDeviceInfo(payload)
        XCTAssertEqual(info?.ieeeAddress, "00:12:4B:00:1C:2D:3E:4F")
        XCTAssertEqual(info?.shortAddress, 0x1234)
        XCTAssertEqual(info?.deviceType, 0x01)
        XCTAssertEqual(info?.deviceState, 0x09)
    }

    func testDeviceInfoRejectsAnErrorStatus() {
        var payload: [UInt8] = [0x00, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
        payload[0] = 0x01
        XCTAssertNil(ZNPProtocol.parseDeviceInfo(payload))
        XCTAssertNil(ZNPProtocol.parseDeviceInfo([0x00, 0x01]))
    }
}
