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
    var layer: SurveyHeatLayer = .signal

    var id: String { scope.rawValue }
    var hasData: Bool { sampleCount > 0 }

    /// One point at the band's centre for the VoiceOver audio graph: measure
    /// region (0), average (1), strongest (2). The descriptor reads these as
    /// a short three-point series so the pitch follows the band spread.
    var accessibilityPoints: [(region: Double, dbm: Double)] {
        guard let averageRSSI, let weakestRSSI, let strongestRSSI else { return [] }
        return [
            (region: 0, dbm: Double(weakestRSSI)),
            (region: 1, dbm: Double(averageRSSI)),
            (region: 2, dbm: Double(strongestRSSI)),
        ]
    }

    /// "−72 dBm average · −84…−58 dBm"
    var detail: String {
        guard let averageRSSI else {
            return sampleCount == 0 ? String(localized: "No points") : String(localized: "No measurement")
        }
        if layer != .signal {
            let range =
                layer.reading(weakestRSSI ?? averageRSSI) + "…"
                + layer.reading(strongestRSSI ?? averageRSSI)
            return String(localized: "Average") + " " + layer.reading(averageRSSI) + " · " + range
        }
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
        bands: [SurveyBandScope] = comparedBands,
        layer: SurveyHeatLayer = .signal,
        requirement: SurveyRequirement = .off
    ) -> [SurveyBandSummary] {
        bands.map { scope in
            let matching = scope.filter(samples)
            let values = matching.compactMap {
                SurveyHeatLayer.measuredValue($0, layer: layer, requirement: requirement)
            }
            return SurveyBandSummary(
                scope: scope,
                sampleCount: matching.count,
                averageRSSI: values.isEmpty
                    ? nil
                    : Int((Double(values.reduce(0, +)) / Double(values.count)).rounded()),
                weakestRSSI: values.min(),
                strongestRSSI: values.max(), layer: layer)
        }
    }
}
