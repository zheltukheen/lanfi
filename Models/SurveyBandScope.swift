import Foundation

/// Which bands the heatmap reads. A walk can cross 2.4, 5 and 6 GHz, and one
/// blended map hides that a 6 GHz cell is several dB below its 2.4 GHz
/// neighbour. NetSpot reports the bands separately for the same reason.
enum SurveyBandScope: String, CaseIterable, Identifiable, Codable, Sendable {
    case all
    case band24
    case band5
    case band6

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return String(localized: "All bands")
        case .band24: return "2.4 GHz"
        case .band5: return "5 GHz"
        case .band6: return "6 GHz"
        }
    }

    /// A sample with no recorded band is only visible in "all": claiming it for
    /// one band would be a guess.
    func includes(_ band: WiFiBand?) -> Bool {
        switch self {
        case .all: return true
        case .band24: return band == .band24
        case .band5: return band == .band5
        case .band6: return band == .band6
        }
    }

    func filter(_ samples: [SurveySample]) -> [SurveySample] {
        guard self != .all else { return samples }
        return samples.filter { includes($0.band) }
    }
}
