import Foundation

/// One band's slice of a walk: how many points it has, how strong they were and
/// how wide the spread is. The comparison sheet draws three of these next to
/// each other so a 6 GHz dead corner is not averaged away by strong 2.4 GHz
/// points.
struct SurveyBandSummary: Equatable, Identifiable, Sendable {
    let scope: SurveyBandScope
    let sampleCount: Int
    let averageRSSI: Int?
    let weakestRSSI: Int?
    let strongestRSSI: Int?

    var id: String { scope.rawValue }
    var hasData: Bool { sampleCount > 0 }

    /// "−72 dBm average · −84…−58 dBm"
    var detail: String {
        guard let averageRSSI else { return String(localized: "No points") }
        let range = String(
            format: String(localized: "%lld…%lld dBm"), weakestRSSI ?? 0,
            strongestRSSI ?? 0)
        return String(
            format: String(localized: "%lld dBm average · %@"), averageRSSI, range)
    }
}

enum SurveyBandComparison {
    static let comparedBands: [SurveyBandScope] = [.band24, .band5, .band6]

    static func summaries(
        samples: [SurveySample],
        bands: [SurveyBandScope] = comparedBands
    ) -> [SurveyBandSummary] {
        bands.map { scope in
            let matching = scope.filter(samples)
            let values = matching.map(\.rssi)
            return SurveyBandSummary(
                scope: scope,
                sampleCount: matching.count,
                averageRSSI: values.isEmpty
                    ? nil
                    : Int((Double(values.reduce(0, +)) / Double(values.count)).rounded()),
                weakestRSSI: values.min(),
                strongestRSSI: values.max())
        }
    }
}
