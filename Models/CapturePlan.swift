import Foundation

/// Bounds a live capture so a busy channel cannot fill the disk, and decides
/// whether data-frame payloads are kept.
struct CaptureLimits: Codable, Equatable {
    /// Rotate the capture file every N million bytes (tcpdump `-C`).
    var maxFileSizeMB: Int?
    /// Keep at most this many rotated files (tcpdump `-W`): the ring overwrites
    /// the oldest part instead of filling the disk. Nil keeps every part.
    var maxFileCount: Int?
    /// G1: rotate every N seconds (tcpdump `-G`). Combined with `-C`, tcpdump
    /// names parts `file`, `file1`, … (and `file0`, `file1`, … once `-W` is in
    /// play), both of which the merge understands, so the capture still ends as
    /// one file.
    var rotationSeconds: Int?
    /// Truncate each data frame to this many captured bytes, keeping every
    /// management and control frame whole. Nil keeps full frames.
    var sliceDataFrameBytes: Int?

    static let none = CaptureLimits()

    static let sizeChoices: [Int] = [50, 100, 250, 500]
    static let fileCountChoices: [Int] = [2, 4, 8]
    static let sliceChoices: [Int] = [128, 256, 512]
    static let rotationChoices: [Int] = [60, 300, 900]

    var rotates: Bool {
        guard let maxFileSizeMB else { return false }
        return maxFileSizeMB > 0
    }

    var slicesDataFrames: Bool {
        guard let sliceDataFrameBytes else { return false }
        return sliceDataFrameBytes > 0
    }

    var keepsARing: Bool {
        guard canKeepARing, let maxFileCount else { return false }
        return maxFileCount >= 2
    }

    var timeRotates: Bool {
        guard let rotationSeconds else { return false }
        return rotationSeconds > 0
    }

    var tcpdumpArguments: [String] {
        var arguments: [String] = []
        if timeRotates, let rotationSeconds {
            arguments.append(contentsOf: ["-G", "\(rotationSeconds)"])
        }
        if let maxFileSizeMB, maxFileSizeMB > 0 {
            arguments.append(contentsOf: ["-C", "\(maxFileSizeMB)"])
        } else if timeRotates {
            // `-G` alone asks tcpdump for strftime names; `-C` makes it use the
            // indexed names LanFi merges. The cap is a safety net, not a target.
            arguments.append(contentsOf: ["-C", "2000"])
        }
        // tcpdump ignores the count once both `-C` and `-G` rotate (its manual
        // says `-W` then only affects the name), so a time-rotated capture has no
        // ring and the size-capped one keeps it.
        if rotates, !timeRotates, let maxFileCount, maxFileCount >= 2 {
            arguments.append(contentsOf: ["-W", "\(maxFileCount)"])
        }
        return arguments
    }

    /// A ring needs size-based rotation: `-W`'s count is ignored when `-G`
    /// rotates too. The picker follows this.
    var canKeepARing: Bool { rotates && !timeRotates }

    var sizeLabel: String {
        guard let maxFileSizeMB, maxFileSizeMB > 0 else {
            return String(localized: "Single file")
        }
        return String(localized: "\(maxFileSizeMB) MB per file")
    }

    var fileCountLabel: String {
        guard canKeepARing, let maxFileCount, maxFileCount >= 2 else {
            return String(localized: "Keep every part")
        }
        return String(localized: "Ring of \(maxFileCount) files")
    }

    var rotationLabel: String {
        guard timeRotates, let rotationSeconds else {
            return String(localized: "No time rotation")
        }
        if rotationSeconds % 60 == 0 {
            return String(localized: "Every \(rotationSeconds / 60) min")
        }
        return String(localized: "Every \(rotationSeconds) s")
    }

    var sliceLabel: String {
        guard let sliceDataFrameBytes, sliceDataFrameBytes > 0 else {
            return String(localized: "Keep full frames")
        }
        return String(localized: "Data frames ≤ \(sliceDataFrameBytes) bytes")
    }
}

/// One channel to listen on. The band is optional because a channel typed by
/// hand may match numbers in two bands; when it is known the tuner picks the
/// right radio instead of the first channel with that number.
struct CaptureChannelRef: Equatable {
    let band: WiFiBand?
    let channel: Int
}

/// Which channels a capture listens on and how long it stays on each one.
/// A single channel pins the interface; a longer list is tuned by the app while
/// tcpdump runs, exactly like the passive scan engine does.
struct CaptureChannelPlan: Equatable {
    let channels: [CaptureChannelRef]
    let dwellMilliseconds: Int

    static let dwellChoices = [100, 150, 250, 500]
    static let minimumDwellMilliseconds = 50
    static let maximumDwellMilliseconds = 1000

    init(channels: [CaptureChannelRef], dwellMilliseconds: Int = 150) {
        var seen = Set<String>()
        self.channels = channels.filter { ref in
            guard (1...233).contains(ref.channel) else { return false }
            let bandKey = ref.band.map { String($0.rawValue) } ?? "-"
            return seen.insert("\(bandKey)-\(ref.channel)").inserted
        }
        self.dwellMilliseconds = min(
            max(dwellMilliseconds, Self.minimumDwellMilliseconds),
            Self.maximumDwellMilliseconds)
    }

    init(channels: [Int], dwellMilliseconds: Int = 150) {
        self.init(
            channels: channels.map { CaptureChannelRef(band: nil, channel: $0) },
            dwellMilliseconds: dwellMilliseconds)
    }

    var isHopping: Bool { channels.count > 1 }

    var cycleSeconds: TimeInterval {
        Double(channels.count * dwellMilliseconds) / 1000
    }

    /// The channel the plan listens on at `elapsed` seconds, or nil when the
    /// plan has nothing to tune.
    func channel(atElapsed elapsed: TimeInterval) -> CaptureChannelRef? {
        guard !channels.isEmpty else { return nil }
        guard dwellMilliseconds > 0 else { return channels.first }
        // Integer milliseconds avoid 0.3 / 0.1 landing on 2.999… and skipping
        // the last channel of the cycle.
        let elapsedMilliseconds = Int((max(0, elapsed) * 1000).rounded())
        let index = (elapsedMilliseconds / dwellMilliseconds) % channels.count
        return channels[index]
    }
}
