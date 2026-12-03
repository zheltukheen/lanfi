import LanFiCore
import XCTest

final class PassiveScanChannelCheckTests: XCTestCase {
    func testMatchingChannelAndBandIsTuned() {
        XCTAssertEqual(
            PassiveScanChannelCheck.verdict(
                plannedChannel: 36, plannedBand: .band5,
                actualChannel: 36, actualBand: .band5),
            .tuned)
    }

    func testSameChannelNumberInAnotherBandIsRejected() {
        XCTAssertEqual(
            PassiveScanChannelCheck.verdict(
                plannedChannel: 5, plannedBand: .band6,
                actualChannel: 5, actualBand: .band24),
            .didNotTake(actualChannel: 5, actualBand: .band24))
    }

    func testRadioStuckOnThePreviousChannelIsRejected() {
        // The N1/A18 Pro failure: setChannel returned success, the radio did not move.
        XCTAssertEqual(
            PassiveScanChannelCheck.verdict(
                plannedChannel: 44, plannedBand: .band5,
                actualChannel: 36, actualBand: .band5),
            .didNotTake(actualChannel: 36, actualBand: .band5))
    }

    func testUnknownBandStillAcceptsTheRightChannelNumber() {
        XCTAssertEqual(
            PassiveScanChannelCheck.verdict(
                plannedChannel: 44, plannedBand: .band5,
                actualChannel: 44, actualBand: .unknown),
            .tuned)
    }

    func testMissingReadBackIsNotTreatedAsASuccess() {
        XCTAssertEqual(
            PassiveScanChannelCheck.verdict(
                plannedChannel: 44, plannedBand: .band5,
                actualChannel: nil, actualBand: .unknown),
            .unreadable)
        XCTAssertEqual(
            PassiveScanChannelCheck.verdict(
                plannedChannel: 44, plannedBand: .band5,
                actualChannel: 0, actualBand: .unknown),
            .unreadable)
    }
}
