import Foundation

/// G9: the survey heatmap paints more than one reading. Signal, noise floor and
/// SNR come from the walk; AP count and interference are computed from the
/// placed APs, because a walk records one serving level per point and cannot
/// know how many radios were audible there.
enum SurveyHeatLayer: String, CaseIterable, Identifiable {
    case signal
    case noise
    case snr
    case apCount
    case interference

    var id: String { rawValue }

    var title: String {
        switch self {
        case .signal: return String(localized: "Signal")
        case .noise: return String(localized: "Noise floor")
        case .snr: return String(localized: "SNR")
        case .apCount: return String(localized: "AP count")
        case .interference: return String(localized: "Interference")
        }
    }

    /// Unit printed at the end of the legend; empty for a count.
    var unit: String {
        switch self {
        case .signal, .noise: return "dBm"
        case .snr, .interference: return "dB"
        case .apCount: return ""
        }
    }

    /// Fixed palette window for a layer whose range is known; nil when the
    /// survey's own readings decide it.
    var fixedScale: HeatPalette.Scale? {
        switch self {
        case .signal, .noise, .snr: return nil
        case .apCount: return HeatPalette.Scale(lower: 0, upper: 4)
        case .interference: return HeatPalette.Scale(lower: 0, upper: 30)
        }
    }

    /// Only a received-power window belongs in the dBm ramp range.
    var clampsToDbmRange: Bool {
        self == .signal || self == .noise
    }

    var isMeasured: Bool {
        self == .signal || self == .noise || self == .snr
    }

    /// APs at or above this level count as covering a cell.
    static let apCountThresholdDbm = -70

    /// One survey point's reading for this layer, or nil when that point did not
    /// measure it (a walk with no noise floor has no SNR either).
    static func measuredValue(_ sample: SurveySample, layer: SurveyHeatLayer) -> Int? {
        switch layer {
        case .signal: return sample.rssi
        case .noise: return sample.noiseDbm
        case .snr: return sample.noiseDbm.map { sample.rssi - $0 }
        case .apCount, .interference: return nil
        }
    }
}

/// Derived readings that need every placed AP's predicted level at a point.
enum SurveyHeatMetrics {
    static func accessPointCount(
        _ predictions: [SurveyPredictor.Prediction],
        thresholdDbm: Int = SurveyHeatLayer.apCountThresholdDbm
    ) -> Int {
        predictions.filter { $0.rssi >= thresholdDbm }.count
    }

    /// Serving power over the sum of every other AP at the same point, capped at
    /// 40 dB so a clean cell prints a readable ceiling instead of an arbitrary
    /// large number. One AP means no interference at all.
    static func interferenceDb(_ predictions: [SurveyPredictor.Prediction]) -> Int? {
        guard !predictions.isEmpty else { return nil }
        let powers = predictions.map { pow(10, Double($0.rssi) / 10) }.sorted(by: >)
        let interference = powers.dropFirst().reduce(0, +)
        guard interference > 0 else { return 40 }
        return min(40, Int((10 * log10(powers[0] / interference)).rounded()))
    }
}
