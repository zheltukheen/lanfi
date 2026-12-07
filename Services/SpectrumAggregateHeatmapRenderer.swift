import CoreGraphics
import Foundation
import ImageIO
import LanFiCore
import UniformTypeIdentifiers

/// G33 — an aggregate view of a spectrum recording: frequency across, signal
/// strength down, brightness by how often the analyzer saw that level.
///
/// The waterfall answers "what happened when"; this answers "where does the
/// energy sit", which is the question a neighbour's wide 80 MHz channel or a
/// microwave leak asks. Nothing here is modelled: every cell counts recorded
/// samples, and an empty recording produces no picture at all.
enum SpectrumAggregateHeatmapRenderer {
    struct Layout: Equatable {
        let width: Int
        let height: Int
        let minimumMHz: Double
        let maximumMHz: Double
        let lowerDBM: Double
        let upperDBM: Double
        let maximumCount: Int
        let sampleCount: Int
        /// Row-major counts; row 0 is the strongest level (`upperDBM`).
        let counts: [Int]

        /// Frequency of the busiest cell, for the caption the caller prints.
        var peakFrequencyMHz: Double? {
            guard let index = counts.firstIndex(of: maximumCount), maximumCount > 0 else {
                return nil
            }
            let column = index % width
            let span = maximumMHz - minimumMHz
            guard span > 0, width > 1 else { return minimumMHz }
            return minimumMHz + span * Double(column) / Double(width - 1)
        }

        /// Signal level of the busiest cell, in dBm.
        var peakDBM: Double? {
            guard let index = counts.firstIndex(of: maximumCount), maximumCount > 0 else {
                return nil
            }
            let row = index / width
            let span = upperDBM - lowerDBM
            guard span > 0, height > 1 else { return upperDBM }
            return upperDBM - span * Double(row) / Double(height - 1)
        }
    }

    enum RenderError: LocalizedError {
        case empty
        case failed

        var errorDescription: String? {
            switch self {
            case .empty: return "The recording has no samples to aggregate."
            case .failed: return "The aggregate heatmap could not be created."
            }
        }
    }

    static func layout(
        for recording: SpectrumRecording, columns: Int = 240, rows: Int = 96
    ) -> Layout? {
        let frames = recording.frames.filter { !$0.amplitudes.isEmpty && $0.stepMHz > 0 }
        guard !frames.isEmpty else { return nil }
        let width = max(columns, 2)
        let height = max(rows, 2)

        let minimumMHz = frames.map(\.startMHz).min() ?? 0
        let maximumMHz =
            frames.map { $0.startMHz + $0.stepMHz * Double(max($0.pointCount - 1, 0)) }.max()
            ?? minimumMHz
        let span = max(maximumMHz - minimumMHz, 1)

        let samples = frames.flatMap { $0.amplitudes }
        let scale = HeatPalette.measured(samples.map { Int($0.rounded()) })
        let lower = scale.lower
        let upper = scale.upper
        let levelSpan = max(upper - lower, 1)

        var counts = [Int](repeating: 0, count: width * height)
        for frame in frames {
            for (index, amplitude) in frame.amplitudes.enumerated() {
                let frequency = frame.startMHz + frame.stepMHz * Double(index)
                let column = Int(((frequency - minimumMHz) / span * Double(width - 1)).rounded())
                let row = Int(((upper - amplitude) / levelSpan * Double(height - 1)).rounded())
                // The measured window trims outliers; a reading outside it still
                // happened, so it lands on the nearest edge instead of being
                // dropped from the count.
                guard (0..<width).contains(column) else { continue }
                counts[min(max(row, 0), height - 1) * width + column] += 1
            }
        }
        let maximum = counts.max() ?? 0
        guard maximum > 0 else { return nil }
        return Layout(
            width: width, height: height, minimumMHz: minimumMHz, maximumMHz: maximumMHz,
            lowerDBM: lower, upperDBM: upper, maximumCount: maximum,
            sampleCount: samples.count, counts: counts)
    }

    static func pngData(
        for recording: SpectrumRecording, columns: Int = 240, rows: Int = 96
    ) throws -> Data {
        guard let layout = layout(for: recording, columns: columns, rows: rows) else {
            throw RenderError.empty
        }
        var pixels = [UInt8](repeating: 0, count: layout.width * layout.height * 4)
        let levelSpan = max(layout.upperDBM - layout.lowerDBM, 1)
        for row in 0..<layout.height {
            let level = layout.upperDBM - levelSpan * Double(row) / Double(max(layout.height - 1, 1))
            let base = HeatPalette.rgb(
                level, scale: HeatPalette.Scale(lower: layout.lowerDBM, upper: layout.upperDBM))
            for column in 0..<layout.width {
                let count = layout.counts[row * layout.width + column]
                guard count > 0 else { continue }
                // The hue follows the level; brightness follows how often that
                // level was seen, so an empty bin stays black.
                let share = Double(count) / Double(max(layout.maximumCount, 1))
                let brightness = 0.25 + 0.75 * share
                let offset = (row * layout.width + column) * 4
                pixels[offset] = UInt8(min(max((base.r * brightness * 255).rounded(), 0), 255))
                pixels[offset + 1] = UInt8(min(max((base.g * brightness * 255).rounded(), 0), 255))
                pixels[offset + 2] = UInt8(min(max((base.b * brightness * 255).rounded(), 0), 255))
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
