import Foundation

/// G28: how a raw RSSI series becomes the number the UI shows.
///
/// The three filters trade reaction speed against steadiness. The fixed-factor
/// EMA is what LanFi shipped before the setting existed and stays the default,
/// so an upgrade never changes what a reading means until the user asks.
public enum SignalSmoothingMode: String, CaseIterable, Sendable {
    /// One gain for every sample: `factor * sample + (1 - factor) * current`.
    case exponential
    /// An EMA whose gain jumps when a sample is far from the current estimate,
    /// so a real move is followed and wobble is not.
    case hysteresis
    /// A scalar Kalman filter over a random-walk model, with the gain derived
    /// from the process and measurement noise instead of being chosen by hand.
    case kalman

    public var title: String {
        switch self {
        case .exponential: return "Exponential average"
        case .hysteresis: return "Hysteresis EMA"
        case .kalman: return "Kalman filter"
        }
    }
}

/// An EMA with two gains: `slowFactor` while the sample stays inside
/// `threshold` dBm of the estimate, `fastFactor` once it leaves it.
public struct HysteresisEMA: Equatable, Sendable {
    public let slowFactor: Double
    public let fastFactor: Double
    public let threshold: Double
    public private(set) var value: Double?

    public init(slowFactor: Double = 0.15, fastFactor: Double = 0.5, threshold: Double = 6) {
        self.slowFactor = min(max(slowFactor, 0.01), 1)
        self.fastFactor = min(max(fastFactor, self.slowFactor), 1)
        self.threshold = max(threshold, 0.1)
    }

    @discardableResult
    public mutating func add(_ sample: Double) -> Double {
        guard let current = value else {
            value = sample
            return sample
        }
        let factor = abs(sample - current) > threshold ? fastFactor : slowFactor
        let next = factor * sample + (1 - factor) * current
        value = next
        return next
    }

    public mutating func reset() {
        value = nil
    }
}

/// A one-dimensional Kalman filter for a random walk: the state is the RSSI,
/// the process adds `processNoise` per second of silence, and `measurementNoise`
/// is the variance of one CoreWLAN reading. The gain starts near one and falls
/// towards `q / (q + r)`-ish steady state as the estimate settles.
public struct KalmanFilter1D: Equatable, Sendable {
    public let processNoise: Double
    public let measurementNoise: Double
    public private(set) var estimate: Double?
    public private(set) var errorEstimate: Double

    public init(processNoise: Double = 0.8, measurementNoise: Double = 16) {
        self.processNoise = max(processNoise, 0)
        self.measurementNoise = max(measurementNoise, 0.01)
        self.errorEstimate = 1
    }

    /// `elapsed` is the time since the previous sample in seconds; a long gap
    /// widens the predicted error, so the next reading is trusted more.
    @discardableResult
    public mutating func add(_ sample: Double, elapsed: TimeInterval = 1) -> Double {
        guard let current = estimate else {
            estimate = sample
            errorEstimate = measurementNoise
            return sample
        }
        errorEstimate += processNoise * max(elapsed, 0)
        let gain = errorEstimate / (errorEstimate + measurementNoise)
        let next = current + gain * (sample - current)
        estimate = next
        errorEstimate *= (1 - gain)
        return next
    }

    public mutating func reset() {
        estimate = nil
        errorEstimate = 1
    }
}
