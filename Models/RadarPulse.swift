import Foundation
import LanFiCore

/// The rules behind the AP Radar: how often the pulse sounds for a given
/// smoothed signal, and when the reading is too old to track.
///
/// Kept apart from the audio and the view so both rules are unit-testable.
enum RadarPulse {
    /// Closer than this and the pulse is as fast as it gets.
    static let strongRSSI: Double = -45
    /// At or below this the pulse is at its slowest; below it nothing changes.
    static let weakRSSI: Double = -90
    static let fastestInterval: TimeInterval = 0.18
    static let slowestInterval: TimeInterval = 1.4

    /// Seconds between pulses, or nil when there is no smoothed reading to
    /// follow (the radar is silent rather than inventing a cadence).
    static func interval(forSmoothedRSSI rssi: Double?) -> TimeInterval? {
        guard let rssi else { return nil }
        // The ends return their exact value rather than an interpolation that
        // lands one float ulp away.
        if rssi >= strongRSSI { return fastestInterval }
        if rssi <= weakRSSI { return slowestInterval }
        let ratio = (rssi - weakRSSI) / (strongRSSI - weakRSSI)
        return slowestInterval - ratio * (slowestInterval - fastestInterval)
    }

    /// True once the newest reading is older than `lostAfter`. A tracker that
    /// never had a reading is stale from the start.
    static func isStale(
        lastSampleAt: Date?, now: Date, lostAfter: TimeInterval = 3
    ) -> Bool {
        guard let lastSampleAt else { return true }
        return now.timeIntervalSince(lastSampleAt) > lostAfter
    }
}
