import ImageIO
import XCTest
import LanFiCore

/// G11: a recording becomes a PNG whose size follows the sweeps and whose rows
/// stay bounded for a long capture.
final class SpectrumWaterfallTests: XCTestCase {
    private func recording(frames: Int, points: Int = 8) -> SpectrumRecording {
        var recording = SpectrumRecording(
            source: "test", startedAt: Date(timeIntervalSince1970: 0))
        for index in 0..<frames {
            let amplitudes = (0..<points).map { -80.0 + Double(($0 + index) % 5) * 5 }
            recording.append(
                SpectrumSweep(
                    source: "test", capturedAt: Date(timeIntervalSince1970: Double(index)),
                    startMHz: 2400, stepMHz: 5, amplitudes: amplitudes),
                at: Date(timeIntervalSince1970: Double(index)))
        }
        return recording
    }

    func testPNGHasTheRecordedShape() throws {
        let data = try SpectrumWaterfallRenderer.pngData(for: recording(frames: 10))
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        XCTAssertEqual(image.width, 8)
        XCTAssertEqual(image.height, 10)
    }

    func testLongRecordingIsSampledDownToTheRowCap() throws {
        let data = try SpectrumWaterfallRenderer.pngData(for: recording(frames: 40), maximumRows: 12)
        let source = try XCTUnwrap(CGImageSourceCreateWithData(data as CFData, nil))
        let image = try XCTUnwrap(CGImageSourceCreateImageAtIndex(source, 0, nil))
        XCTAssertEqual(image.height, 12)
        XCTAssertEqual(image.width, 8)
    }

    func testEmptyRecordingIsAnError() {
        let recording = SpectrumRecording(source: "test", startedAt: Date())
        XCTAssertThrowsError(try SpectrumWaterfallRenderer.pngData(for: recording))
        XCTAssertNil(SpectrumWaterfallRenderer.layout(for: recording))
    }
}
