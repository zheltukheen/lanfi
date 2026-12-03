import XCTest
import LanFiCore

final class SpectrumRecordingTests: XCTestCase {
    private func sweep(values: [Double] = [-90, -70, -50], start: Double = 2400) -> SpectrumSweep {
        SpectrumSweep(
            source: "test", capturedAt: Date(timeIntervalSince1970: 0),
            startMHz: start, stepMHz: 0.05, amplitudes: values
        )
    }

    private func recording(
        frames: Int = 3, step: TimeInterval = 0.2, frameLimit: Int = 3600
    ) -> SpectrumRecording {
        let start = Date(timeIntervalSince1970: 0)
        var recording = SpectrumRecording(source: "RF Explorer", startedAt: start, frameLimit: frameLimit)
        for index in 0..<frames {
            recording.append(
                sweep(values: [-90, -70, -50 - Double(index)]), at: start.addingTimeInterval(Double(index) * step))
        }
        return recording
    }

    func testFramesKeepOffsetsAndCadence() {
        let recording = recording(frames: 4, step: 0.25)
        XCTAssertEqual(recording.frameCount, 4)
        XCTAssertEqual(recording.duration, 0.75, accuracy: 0.0001)
        XCTAssertEqual(recording.cadence, 0.25, accuracy: 0.0001)
        XCTAssertEqual(recording.frames.map(\.offset), [0, 0.25, 0.5, 0.75])
    }

    func testFrameLimitDropsOldestFrames() {
        let recording = recording(frames: 10, frameLimit: 4)
        XCTAssertEqual(recording.frameCount, 4)
        XCTAssertEqual(recording.frames.first?.offset ?? -1, 1.2, accuracy: 0.0001)
        XCTAssertEqual(recording.frames.last?.offset ?? -1, 1.8, accuracy: 0.0001)
    }

    func testDurationLimitTrimsFromTheFront() {
        let start = Date(timeIntervalSince1970: 0)
        var recording = SpectrumRecording(source: "test", startedAt: start, durationLimit: 1.0)
        for index in 0..<10 {
            recording.append(sweep(), at: start.addingTimeInterval(Double(index) * 0.5))
        }
        XCTAssertEqual(recording.frames.first?.offset ?? -1, 3.5, accuracy: 0.0001)
        let span = (recording.frames.last?.offset ?? 0) - (recording.frames.first?.offset ?? 0)
        XCTAssertEqual(span, 1.0, accuracy: 0.0001)
    }

    func testSweepAtOffsetRebuildsTheSourceFrame() {
        let recording = recording(frames: 3, step: 1)
        let sweep = recording.sweep(at: 1)
        XCTAssertEqual(sweep?.amplitudes, [-90, -70, -51])
        XCTAssertEqual(sweep?.startMHz, 2400)
        XCTAssertEqual(sweep?.source, "RF Explorer")
        XCTAssertEqual(sweep?.capturedAt.timeIntervalSince1970 ?? -1, 1, accuracy: 0.0001)
        XCTAssertEqual(recording.index(at: 0.9), 1)
        XCTAssertNil(recording.sweep(at: 99))
    }

    func testRoundTripThroughData() throws {
        let original = recording(frames: 5, step: 0.1)
        let decoded = try SpectrumRecording.decode(try original.data())
        XCTAssertEqual(decoded.frameCount, 5)
        XCTAssertEqual(decoded.frames, original.frames)
        XCTAssertEqual(decoded.source, "RF Explorer")
        XCTAssertEqual(decoded.cadence, original.cadence, accuracy: 0.0001)
    }

    func testTruncatedDataIsRejected() throws {
        let data = try recording().data()
        let truncated = data.prefix(data.count - 20)
        XCTAssertThrowsError(try SpectrumRecording.decode(Data(truncated))) { error in
            XCTAssertEqual(error as? SpectrumRecording.DecodingError, .truncated)
        }
        XCTAssertThrowsError(try SpectrumRecording.decode(Data())) { error in
            XCTAssertEqual(error as? SpectrumRecording.DecodingError, .empty)
        }
    }

    func testUnsupportedVersionIsRejected() throws {
        let start = Date(timeIntervalSince1970: 0)
        var recording = SpectrumRecording(source: "test", startedAt: start)
        recording.append(sweep(), at: start)
        var encoded = try XCTUnwrap(
            JSONSerialization.jsonObject(with: recording.data()) as? [String: Any]
        )
        encoded["version"] = SpectrumRecording.formatVersion + 1
        let data = try JSONSerialization.data(withJSONObject: encoded)
        XCTAssertThrowsError(try SpectrumRecording.decode(data)) { error in
            XCTAssertEqual(
                error as? SpectrumRecording.DecodingError,
                .unsupportedVersion(SpectrumRecording.formatVersion + 1)
            )
        }
    }

    func testFullRecordingStopsAtLimit() {
        let recording = recording(frames: 3, frameLimit: 3)
        XCTAssertTrue(recording.isFull)
        XCTAssertFalse(self.recording(frames: 2, frameLimit: 3).isFull)
    }
}
