import XCTest
import LanFiCore

final class NeighborReportParserTests: XCTestCase {
    func testMinimalNeighborReport() throws {
        let bytes: [UInt8] = [
            0x34, 0x0D,
            0x00, 0x11, 0x22, 0x33, 0x44, 0x55,
            0xAF, 0x58, 0x00, 0x00,
            0x51, 0x06, 0x07,
        ]
        let parsed = NeighborReportParser.parseElements(Data(bytes))
        XCTAssertEqual(parsed.leftover, 0)
        let report = try XCTUnwrap(parsed.reports.first)
        XCTAssertEqual(report.bssid, "00:11:22:33:44:55")
        XCTAssertEqual(report.bssidInfo, 0x0000_58AF)
        XCTAssertEqual(report.operatingClass, 81)
        XCTAssertEqual(report.channelNumber, 6)
        XCTAssertEqual(report.phyType, 7)
        XCTAssertEqual(report.reachabilityLabel, "reachable")
        XCTAssertTrue(report.sameSecurity)
        XCTAssertTrue(report.sameKeyScope)
        XCTAssertTrue(report.qos)
        XCTAssertTrue(report.radioMeasurement)
        XCTAssertTrue(report.highThroughput)
        XCTAssertTrue(report.veryHighThroughput)
        XCTAssertTrue(report.he)
        XCTAssertTrue(report.subelements.isEmpty)
    }

    func testSubelementsPreferenceAndTSF() throws {
        let bytes: [UInt8] = [
            0x34, 0x16,
            0xAA, 0xBB, 0xCC, 0xDD, 0xEE, 0xFF,
            0x03, 0x00, 0x00, 0x00,
            0x73, 0x24, 0x09,
            0x03, 0x01, 0xFF,
            0x01, 0x04, 0x34, 0x12, 0x64, 0x00,
        ]
        let report = try XCTUnwrap(NeighborReportParser.parseElements(Data(bytes)).reports.first)
        XCTAssertEqual(report.subelements.map(\.id), [3, 1])
        XCTAssertTrue(report.detailLines.contains { $0.contains("Candidate Preference: 255") })
        XCTAssertTrue(report.detailLines.contains { $0.contains("offset 4660, beacon interval 100") })
    }

    func testTruncatedAndShortElementsAreSafe() {
        let truncated: [UInt8] = [
            0x34, 0x0D, 0x00, 0x11, 0x22, 0x33, 0x44, 0x55, 0xAF, 0x58, 0x00, 0x00,
        ]
        let parsed = NeighborReportParser.parseElements(Data(truncated))
        XCTAssertTrue(parsed.reports.isEmpty)
        XCTAssertEqual(parsed.leftover, 12)

        let short: [UInt8] = [0x34, 0x05, 0x00, 0x11, 0x22, 0x33, 0x44]
        let shortParsed = NeighborReportParser.parseElements(Data(short))
        XCTAssertTrue(shortParsed.reports.isEmpty)
        XCTAssertEqual(shortParsed.leftover, 0)
    }

    func testUnknownSubelementIsSkippedAndOverrunIsDropped() throws {
        let unknown: [UInt8] = [
            0x34, 0x14, 0x00, 0x11, 0x22, 0x33, 0x44, 0x55, 0x03, 0x00, 0x00, 0x00,
            0x51, 0x06, 0x07, 0x63, 0x02, 0xAA, 0xBB, 0x03, 0x01, 0x0A,
        ]
        let report = try XCTUnwrap(NeighborReportParser.parseElements(Data(unknown)).reports.first)
        XCTAssertEqual(report.subelements.map(\.id), [0x63, 0x03])

        let overrun: [UInt8] = [
            0x34, 0x10, 0x00, 0x11, 0x22, 0x33, 0x44, 0x55, 0x03, 0x00, 0x00, 0x00,
            0x51, 0x06, 0x07, 0x03, 0x05, 0xFF,
        ]
        let overrunReport = try XCTUnwrap(
            NeighborReportParser.parseElements(Data(overrun)).reports.first)
        XCTAssertTrue(overrunReport.subelements.isEmpty)
    }
}
