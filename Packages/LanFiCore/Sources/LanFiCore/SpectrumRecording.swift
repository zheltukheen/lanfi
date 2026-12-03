import Foundation

/// One sweep inside a recording, kept with its offset from the recording
/// start so a replay can follow the recorded cadence instead of the clock.
public struct SpectrumRecordingFrame: Equatable, Codable, Sendable {
    public var offset: TimeInterval
    public var startMHz: Double
    public var stepMHz: Double
    public var amplitudes: [Double]

    public init(offset: TimeInterval, startMHz: Double, stepMHz: Double, amplitudes: [Double]) {
        self.offset = offset
        self.startMHz = startMHz
        self.stepMHz = stepMHz
        self.amplitudes = amplitudes
    }

    public var pointCount: Int { amplitudes.count }
}

/// A bounded recording of hardware spectrum sweeps (G11). Frames are appended
/// while the analyzer streams, trimmed to the frame and duration limits, and
/// persisted as one local JSON file — nothing leaves the Mac.
public struct SpectrumRecording: Equatable, Codable, Sendable {
    public enum DecodingError: LocalizedError, Equatable, Sendable {
        case empty
        case truncated
        case unsupportedVersion(Int)
        case invalidFrame

        public var errorDescription: String? {
            switch self {
            case .empty:
                return "The recording file is empty."
            case .truncated:
                return "The recording is truncated or not a LanFi spectrum recording."
            case .unsupportedVersion(let version):
                return "The recording was written by a newer version (format \(version))."
            case .invalidFrame:
                return "The recording contains a frame that cannot be replayed."
            }
        }
    }

    public static let formatVersion = 1
    /// Ten minutes at the six frames per second an RF Explorer streams.
    public static let defaultFrameLimit = 3600
    /// A hard ceiling so a forgotten recording cannot grow without bound.
    public static let defaultDurationLimit: TimeInterval = 1200

    public private(set) var version: Int
    public let source: String
    public let startedAt: Date
    public private(set) var frames: [SpectrumRecordingFrame]
    public var frameLimit: Int
    public var durationLimit: TimeInterval

    public init(
        source: String,
        startedAt: Date,
        frameLimit: Int = defaultFrameLimit,
        durationLimit: TimeInterval = defaultDurationLimit,
        frames: [SpectrumRecordingFrame] = []
    ) {
        self.version = Self.formatVersion
        self.source = source
        self.startedAt = startedAt
        self.frames = frames
        self.frameLimit = max(frameLimit, 1)
        self.durationLimit = max(durationLimit, 0)
    }

    public var isEmpty: Bool { frames.isEmpty }
    public var frameCount: Int { frames.count }
    public var duration: TimeInterval { frames.last?.offset ?? 0 }
    public var isFull: Bool { frames.count >= frameLimit || duration >= durationLimit }

    /// Median gap between frames, which is what a replay should follow.
    public var cadence: TimeInterval {
        let gaps = zip(frames.dropFirst(), frames).map { $0.offset - $1.offset }.filter { $0 > 0 }.sorted()
        guard !gaps.isEmpty else { return 0.5 }
        return gaps[gaps.count / 2]
    }

    public mutating func append(_ sweep: SpectrumSweep, at date: Date) {
        guard sweep.pointCount > 1 else { return }
        let offset = max(0, date.timeIntervalSince(startedAt))
        frames.append(
            SpectrumRecordingFrame(
                offset: offset,
                startMHz: sweep.startMHz,
                stepMHz: sweep.stepMHz,
                amplitudes: sweep.amplitudes
            )
        )
        trim()
    }

    /// Drops the oldest frames once either limit is exceeded, so a recording
    /// always describes a contiguous, bounded window of time.
    public mutating func trim() {
        if frames.count > frameLimit {
            frames.removeFirst(frames.count - frameLimit)
        }
        guard durationLimit > 0, let last = frames.last else { return }
        while let first = frames.first, last.offset - first.offset > durationLimit {
            frames.removeFirst()
        }
    }

    public func frame(at index: Int) -> SpectrumRecordingFrame? {
        guard frames.indices.contains(index) else { return nil }
        return frames[index]
    }

    public func index(at offset: TimeInterval) -> Int? {
        guard !frames.isEmpty else { return nil }
        return frames.enumerated().min { lhs, rhs in
            abs(lhs.element.offset - offset) < abs(rhs.element.offset - offset)
        }?.offset
    }

    public func sweep(at index: Int) -> SpectrumSweep? {
        guard let frame = frame(at: index) else { return nil }
        return SpectrumSweep(
            source: source,
            capturedAt: startedAt.addingTimeInterval(frame.offset),
            startMHz: frame.startMHz,
            stepMHz: frame.stepMHz,
            amplitudes: frame.amplitudes
        )
    }

    public func sweep(at offset: TimeInterval) -> SpectrumSweep? {
        guard let index = index(at: offset) else { return nil }
        return sweep(at: index)
    }

    public func data() throws -> Data {
        try JSONEncoder().encode(self)
    }

    /// Decodes a saved recording and rejects anything a replay would have to
    /// guess at: an empty file, a newer format, unordered frames or frames
    /// with no frequency grid.
    public static func decode(_ data: Data) throws -> SpectrumRecording {
        guard !data.isEmpty else { throw DecodingError.empty }
        let recording: SpectrumRecording
        do {
            recording = try JSONDecoder().decode(SpectrumRecording.self, from: data)
        } catch {
            throw DecodingError.truncated
        }
        guard recording.version <= formatVersion else {
            throw DecodingError.unsupportedVersion(recording.version)
        }
        guard !recording.frames.isEmpty else { throw DecodingError.empty }
        var previous = -TimeInterval.infinity
        for frame in recording.frames {
            guard frame.pointCount > 1, frame.stepMHz > 0, frame.offset >= previous else {
                throw DecodingError.invalidFrame
            }
            previous = frame.offset
        }
        return recording
    }
}
