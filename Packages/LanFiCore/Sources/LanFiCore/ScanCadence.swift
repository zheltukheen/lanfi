import Foundation

/// Chooses the scan interval for the current app state.
///
/// The base interval is what the user picked. When the app is in the
/// background or macOS is in Low Power Mode the interval grows so a long
/// monitoring session does not drain the battery with a scan every 3 seconds.
public struct ScanCadence: Equatable, Sendable {
    public static let allowed = 0.5...60.0

    public static func parse(_ text: String) -> TimeInterval? {
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: ",", with: ".")
        guard let seconds = Double(value), allowed.contains(seconds) else { return nil }
        return seconds
    }

    public static func choices(including current: TimeInterval) -> [TimeInterval] {
        let presets: [TimeInterval] = [1, 2, 3, 5, 10, 30, 60]
        guard allowed.contains(current), !presets.contains(current) else { return presets }
        return (presets + [current]).sorted()
    }

    public let baseInterval: TimeInterval
    public let reduceInBackground: Bool
    public let lowPowerMode: Bool

    public init(baseInterval: TimeInterval, reduceInBackground: Bool, lowPowerMode: Bool) {
        self.baseInterval = baseInterval
        self.reduceInBackground = reduceInBackground
        self.lowPowerMode = lowPowerMode
    }

    public func interval(isForeground: Bool) -> TimeInterval {
        guard reduceInBackground else { return baseInterval }
        var interval = max(1, baseInterval)
        if !isForeground {
            interval = max(interval, 15)
        }
        if lowPowerMode {
            interval = max(interval, 30)
        }
        return min(interval, 300)
    }
}
