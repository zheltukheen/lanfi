import LanFiCore
import XCTest

/// G33 — the aggregate heatmap counts recorded samples; it models nothing.
final class SpectrumAggregateHeatmapTests: XCTestCase {
    private func recording(frames: [SpectrumRecordingFrame]) -> SpectrumRecording {
        SpectrumRecording(
            source: "test", startedAt: Date(timeIntervalSince1970: 0), frames: frames)
    }

    func testEverySampledPointLandsInACell() {
        let frames = [
            SpectrumRecordingFrame(
                offset: 0, startMHz: 2400, stepMHz: 10, amplitudes: [-40, -60, -80]),
            SpectrumRecordingFrame(
                offset: 0.5, startMHz: 2400, stepMHz: 10, amplitudes: [-50, -60, -70]),
        ]
        let layout = SpectrumAggregateHeatmapRenderer.layout(
            for: recording(frames: frames), columns: 3, rows: 3)
        XCTAssertEqual(layout?.sampleCount, 6)
        XCTAssertEqual(layout?.counts.reduce(0, +), 6)
        XCTAssertEqual(layout?.maximumCount, 2)
        XCTAssertEqual(layout?.minimumMHz, 2400)
        XCTAssertEqual(layout?.maximumMHz, 2420)
    }

    func testPeakSitsOnTheBusiestCell() {
        // The second point of both frames shares one frequency and level.
        let frames = [
            SpectrumRecordingFrame(
                offset: 0, startMHz: 2400, stepMHz: 10, amplitudes: [-80, -40, -80]),
            SpectrumRecordingFrame(
                offset: 0.5, startMHz: 2400, stepMHz: 10, amplitudes: [-80, -40, -80]),
        ]
        let layout = SpectrumAggregateHeatmapRenderer.layout(
            for: recording(frames: frames), columns: 3, rows: 3)
        XCTAssertEqual(layout?.maximumCount, 2)
        XCTAssertEqual(layout?.peakFrequencyMHz, 2410)
        XCTAssertEqual(layout?.peakDBM, -40)
    }

    func testEmptyRecordingHasNoLayoutAndNoImage() {
        let empty = recording(frames: [])
        XCTAssertNil(SpectrumAggregateHeatmapRenderer.layout(for: empty))
        XCTAssertThrowsError(try SpectrumAggregateHeatmapRenderer.pngData(for: empty))
    }

    func testPNGIsAValidImage() throws {
        let frames = [
            SpectrumRecordingFrame(
                offset: 0, startMHz: 5180, stepMHz: 20, amplitudes: [-55, -70, -85])
        ]
        let data = try SpectrumAggregateHeatmapRenderer.pngData(
            for: recording(frames: frames), columns: 24, rows: 12)
        XCTAssertGreaterThan(data.count, 100)
        XCTAssertEqual(Array(data.prefix(8)), [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
    }
}
