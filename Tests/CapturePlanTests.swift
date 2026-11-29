import XCTest

final class CapturePlanTests: XCTestCase {
    func testChannelPlanHopsInOrderAndWraps() {
        let plan = CaptureChannelPlan(channels: [36, 40, 44], dwellMilliseconds: 100)
        XCTAssertTrue(plan.isHopping)
        XCTAssertEqual(plan.channel(atElapsed: 0)?.channel, 36)
        XCTAssertEqual(plan.channel(atElapsed: 0.1)?.channel, 40)
        XCTAssertEqual(plan.channel(atElapsed: 0.25)?.channel, 44)
        XCTAssertEqual(plan.channel(atElapsed: 0.3)?.channel, 36)
        XCTAssertEqual(plan.cycleSeconds, 0.3, accuracy: 0.001)
    }

    func testSingleChannelPlanDoesNotHop() {
        let plan = CaptureChannelPlan(channels: [6], dwellMilliseconds: 150)
        XCTAssertFalse(plan.isHopping)
        XCTAssertEqual(plan.channel(atElapsed: 12)?.channel, 6)
    }

    func testPlanDropsInvalidChannelsAndClampsDwell() {
        let plan = CaptureChannelPlan(channels: [0, 1, 1, 300, 6], dwellMilliseconds: 1)
        XCTAssertEqual(plan.channels.map(\.channel), [1, 6])
        XCTAssertEqual(plan.dwellMilliseconds, CaptureChannelPlan.minimumDwellMilliseconds)
    }

    func testEmptyPlanHasNoChannel() {
        XCTAssertNil(CaptureChannelPlan(channels: [Int]()).channel(atElapsed: 1))
    }

    func testBandIsKeptWithTheChannelNumber() {
        let plan = CaptureChannelPlan(channels: [
            CaptureChannelRef(band: .band6, channel: 5),
            CaptureChannelRef(band: .band24, channel: 5),
        ])
        XCTAssertEqual(plan.channels.count, 2)
        XCTAssertEqual(plan.channels[0].band, .band6)
        XCTAssertEqual(plan.channels[1].band, .band24)
    }

    func testLimitsProduceOnlyTheSizeArgument() {
        let rotating = CaptureLimits(maxFileSizeMB: 50, sliceDataFrameBytes: 128)
        XCTAssertTrue(rotating.rotates)
        XCTAssertTrue(rotating.slicesDataFrames)
        XCTAssertEqual(rotating.tcpdumpArguments, ["-C", "50"])
        XCTAssertEqual(CaptureLimits.none.tcpdumpArguments, [])
        XCTAssertFalse(CaptureLimits.none.rotates)
        XCTAssertFalse(CaptureLimits(maxFileSizeMB: 0, sliceDataFrameBytes: 0).rotates)
    }

    func testFileCountAddsTheRingArgument() {
        let ring = CaptureLimits(
            maxFileSizeMB: 100, maxFileCount: 4, sliceDataFrameBytes: nil)
        XCTAssertTrue(ring.keepsARing)
        XCTAssertEqual(ring.tcpdumpArguments, ["-C", "100", "-W", "4"])
        XCTAssertTrue(ring.fileCountLabel.contains("4"))

        let unbounded = CaptureLimits(maxFileSizeMB: 100, sliceDataFrameBytes: nil)
        XCTAssertFalse(unbounded.keepsARing)
        XCTAssertEqual(unbounded.tcpdumpArguments, ["-C", "100"])

        // A count without a size makes no sense: tcpdump needs -C or -G to
        // rotate at all, so the argument is dropped.
        XCTAssertFalse(
            CaptureLimits(maxFileCount: 4, sliceDataFrameBytes: nil).keepsARing)
        XCTAssertEqual(
            CaptureLimits(maxFileCount: 4, sliceDataFrameBytes: nil).tcpdumpArguments, [])
    }

    func testPreferredOnlyKeepsJustThePSCChannels() {
        let available = [
            SupportedChannel(band: .band6, channel: 5),
            SupportedChannel(band: .band6, channel: 6),
            SupportedChannel(band: .band5, channel: 36),
        ]
        let all = CaptureProfile.channels(for: [.band6], available: available)
        XCTAssertEqual(all, [5, 6])
        let preferred = CaptureProfile.channels(
            for: [.band6], available: available, pscOnly: true)
        XCTAssertEqual(preferred, [5])
        // PSC filtering never drops channels from other bands.
        let mixed = CaptureProfile.channels(
            for: [.band6, .band5], available: available, pscOnly: true)
        XCTAssertEqual(mixed, [5, 36])
    }
}

/// G1: time-based rotation uses tcpdump's indexed parts so the existing merge
/// still ends the capture as one file.
final class CaptureTimeRotationTests: XCTestCase {
    func testTimeRotationAlsoAsksForIndexedNames() {
        let limits = CaptureLimits(maxFileSizeMB: nil, rotationSeconds: 300)
        XCTAssertTrue(limits.timeRotates)
        XCTAssertEqual(limits.tcpdumpArguments, ["-G", "300", "-C", "2000"])
        XCTAssertEqual(limits.rotationLabel, "Every 5 min")
    }

    /// tcpdump ignores `-W`'s count once `-C` and `-G` both rotate, so a
    /// time-rotated capture is not offered a ring that would not exist.
    func testTimeRotationDropsTheRingCount() {
        let limits = CaptureLimits(maxFileSizeMB: 100, maxFileCount: 4, rotationSeconds: 60)
        XCTAssertEqual(limits.tcpdumpArguments, ["-G", "60", "-C", "100"])
        XCTAssertFalse(limits.keepsARing)
        XCTAssertFalse(limits.canKeepARing)
    }

    func testNoRotationKeepsTheSingleFileCommand() {
        XCTAssertEqual(CaptureLimits.none.tcpdumpArguments, [])
        XCTAssertFalse(CaptureLimits.none.timeRotates)
        XCTAssertEqual(CaptureLimits.none.rotationLabel, "No time rotation")
    }
}
