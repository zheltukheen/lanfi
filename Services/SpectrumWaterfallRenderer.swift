import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers
import LanFiCore

/// G11: turns a spectrum recording into one PNG waterfall, newest sweep at the
/// top. The image keeps the recording's own frequency range and uses the same
/// heat ramp as the survey map, so a saved picture matches what the replay
/// showed.
enum SpectrumWaterfallRenderer {
    struct Layout: Equatable {
        let width: Int
        let height: Int
        let minimumMHz: Double
        let maximumMHz: Double
        let scale: HeatPalette.Scale
        let firstFrame: Int
        let lastFrame: Int
    }

    enum RenderError: LocalizedError {
        case empty
        case noFrames
        case failed

        var errorDescription: String? {
            switch self {
            case .empty: return "The recording has no frames to draw."
            case .noFrames: return "The recording has no frames to draw."
            case .failed: return "The waterfall image could not be created."
            }
        }
    }

    /// Rows are frames (oldest at the bottom); columns are evenly spaced across
    /// the recorded frequency span. A long recording is sampled down to
    /// `maximumRows` so the PNG stays a readable size.
    static func layout(for recording: SpectrumRecording, maximumRows: Int = 600) -> Layout? {
        let frames = recording.frames.filter { !$0.amplitudes.isEmpty && $0.stepMHz > 0 }
        guard !frames.isEmpty else { return nil }
        let columns = max(frames.map(\.pointCount).max() ?? 0, 2)
        let minimum = frames.map(\.startMHz).min() ?? 0
        let maximum =
            frames.map { $0.startMHz + $0.stepMHz * Double(max($0.pointCount - 1, 0)) }.max()
            ?? minimum
        var sampled: [Int] = []
        for frame in frames {
            let stride = max(1, frame.amplitudes.count / 64)
            for value in frame.amplitudes.enumerated() where value.offset % stride == 0 {
                sampled.append(Int(value.element.rounded()))
            }
        }
        let rows = min(frames.count, max(maximumRows, 1))
        return Layout(
            width: columns, height: rows, minimumMHz: minimum, maximumMHz: maximum,
            scale: HeatPalette.measured(sampled),
            firstFrame: recording.frames.firstIndex(where: { $0 == frames[0] }) ?? 0,
            lastFrame: recording.frames.firstIndex(where: { $0 == frames[frames.count - 1] })
                ?? frames.count - 1)
    }

    static func pngData(for recording: SpectrumRecording, maximumRows: Int = 600) throws -> Data {
        guard let layout = layout(for: recording, maximumRows: maximumRows) else {
            throw RenderError.empty
        }
        let frames = recording.frames
        var pixels = [UInt8](repeating: 0, count: layout.width * layout.height * 4)
        let used = min(
            frames.count, max(1, Int((Double(frames.count) / Double(layout.height)).rounded(.up))))
        for row in 0..<layout.height {
            // Newest sweep on top; when downsampling, take the last frame of
            // each row's slice so a short peak is not skipped.
            let frameIndex = min(
                layout.lastFrame - row * used, frames.count - 1)
            guard frames.indices.contains(frameIndex) else { continue }
            let frame = frames[frameIndex]
            let span = layout.maximumMHz - layout.minimumMHz
            for column in 0..<layout.width {
                let frequency =
                    span <= 0
                    ? layout.minimumMHz
                    : layout.minimumMHz + span * Double(column) / Double(max(layout.width - 1, 1))
                let position = Int(((frequency - frame.startMHz) / frame.stepMHz).rounded())
                let index = min(max(position, 0), frame.amplitudes.count - 1)
                let color = HeatPalette.rgb(frame.amplitudes[index], scale: layout.scale)
                let offset = (row * layout.width + column) * 4
                pixels[offset] = UInt8(min(max((color.r * 255).rounded(), 0), 255))
                pixels[offset + 1] = UInt8(min(max((color.g * 255).rounded(), 0), 255))
                pixels[offset + 2] = UInt8(min(max((color.b * 255).rounded(), 0), 255))
                pixels[offset + 3] = 255
            }
        }
        guard
            let provider = CGDataProvider(data: Data(pixels) as CFData),
            let image = CGImage(
                width: layout.width, height: layout.height, bitsPerComponent: 8,
                bitsPerPixel: 32, bytesPerRow: layout.width * 4,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: provider, decode: nil, shouldInterpolate: false,
                intent: .defaultIntent)
        else { throw RenderError.failed }
        let data = NSMutableData()
        guard
            let destination = CGImageDestinationCreateWithData(
                data, UTType.png.identifier as CFString, 1, nil)
        else { throw RenderError.failed }
        CGImageDestinationAddImage(destination, image, nil)
        guard CGImageDestinationFinalize(destination) else { throw RenderError.failed }
        return data as Data
    }
}
