import Foundation

/// One sweep inside a recording, kept with its offset from the recording
/// start so a replay can follow the recorded cadence instead of the clock.
struct SpectrumRecordingFrame: Equatable, Codable {
    var offset: TimeInterval
    var startMHz: Double
    var stepMHz: Double
    var amplitudes: [Double]

    var pointCount: Int { amplitudes.count }
}

/// A bounded recording of hardware spectrum sweeps (G11). Frames are appended
/// while the analyzer streams, trimmed to the frame and duration limits, and
/// persisted as one local JSON file — nothing leaves the Mac.
struct SpectrumRecording: Equatable, Codable {
    enum DecodingError: LocalizedError, Equatable {
        case empty
        case truncated
        case unsupportedVersion(Int)
        case invalidFrame

        var errorDescription: String? {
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

    static let formatVersion = 1
    /// Ten minutes at the six frames per second an RF Explorer streams.
    static let defaultFrameLimit = 3600
    /// A hard ceiling so a forgotten recording cannot grow without bound.
    static let defaultDurationLimit: TimeInterval = 1200

    private(set) var version: Int
    let source: String
    let startedAt: Date
    private(set) var frames: [SpectrumRecordingFrame]
    var frameLimit: Int
    var durationLimit: TimeInterval

    init(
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

    var isEmpty: Bool { frames.isEmpty }
    var frameCount: Int { frames.count }
    var duration: TimeInterval { frames.last?.offset ?? 0 }
    var isFull: Bool { frames.count >= frameLimit || duration >= durationLimit }

    /// Median gap between frames, which is what a replay should follow.
    var cadence: TimeInterval {
        let gaps = zip(frames.dropFirst(), frames).map { $0.offset - $1.offset }.filter { $0 > 0 }.sorted()
        guard !gaps.isEmpty else { return 0.5 }
        return gaps[gaps.count / 2]
    }

    mutating func append(_ sweep: SpectrumSweep, at date: Date) {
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
    mutating func trim() {
        if frames.count > frameLimit {
            frames.removeFirst(frames.count - frameLimit)
        }
        guard durationLimit > 0, let last = frames.last else { return }
        while let first = frames.first, last.offset - first.offset > durationLimit {
            frames.removeFirst()
        }
    }

    func frame(at index: Int) -> SpectrumRecordingFrame? {
        guard frames.indices.contains(index) else { return nil }
        return frames[index]
    }

    func index(at offset: TimeInterval) -> Int? {
        guard !frames.isEmpty else { return nil }
        return frames.enumerated().min { lhs, rhs in
            abs(lhs.element.offset - offset) < abs(rhs.element.offset - offset)
        }?.offset
    }

    func sweep(at index: Int) -> SpectrumSweep? {
        guard let frame = frame(at: index) else { return nil }
        return SpectrumSweep(
            source: source,
            capturedAt: startedAt.addingTimeInterval(frame.offset),
            startMHz: frame.startMHz,
            stepMHz: frame.stepMHz,
            amplitudes: frame.amplitudes
        )
    }

    func sweep(at offset: TimeInterval) -> SpectrumSweep? {
        guard let index = index(at: offset) else { return nil }
        return sweep(at: index)
    }

    func data() throws -> Data {
        try JSONEncoder().encode(self)
    }

    /// Decodes a saved recording and rejects anything a replay would have to
    /// guess at: an empty file, a newer format, unordered frames or frames
    /// with no frequency grid.
    static func decode(_ data: Data) throws -> SpectrumRecording {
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
