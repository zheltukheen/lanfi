import AppKit
import Foundation

/// The soft pulse behind the AP Radar.
///
/// One system sound with its volume lowered, repeated at whatever interval the
/// smoothed signal asks for. `RepeatingTimer` cannot change its cadence, so a
/// new interval restarts it; `stop()` always silences the audio, which is the
/// part the radar screen promises when it is closed or stopped.
@MainActor
final class RadarPulsePlayer: ObservableObject {
    static let soundName = NSSound.Name("Ping")
    static let volume: Float = 0.35

    @Published private(set) var isPlaying = false
    @Published private(set) var interval: TimeInterval?

    private let sound = NSSound(named: RadarPulsePlayer.soundName)
    private let poller = RepeatingTimer()

    init() {
        sound?.volume = Self.volume
    }

    /// Starts, restarts at a new cadence, or goes silent when there is no
    /// interval to follow. Already playing at the same interval is a no-op.
    func update(interval newInterval: TimeInterval?) {
        guard let newInterval else {
            stop()
            return
        }
        if isPlaying, interval == newInterval { return }
        poller.stop()
        interval = newInterval
        isPlaying = true
        poller.start(interval: newInterval, tolerance: 0.1) { [weak self] in
            self?.sound?.stop()
            self?.sound?.play()
        }
        sound?.stop()
        sound?.play()
    }

    /// Silences the audio and forgets the cadence.
    func stop() {
        poller.stop()
        sound?.stop()
        isPlaying = false
        interval = nil
    }
}
