import Foundation

/// The material of the slab between this floor and the one below. The number
/// still drives the 3D predictor; the name is what the floor card, the picker
/// and a report show, so a user picks "Concrete" instead of guessing 15 dB.
enum SurveySlabMaterial: String, CaseIterable, Identifiable, Codable, Sendable {
    case drywall
    case wood
    case concrete
    case metalDeck

    var id: String { rawValue }

    var title: String {
        switch self {
        case .drywall: return String(localized: "Drywall")
        case .wood: return String(localized: "Wood")
        case .concrete: return String(localized: "Concrete")
        case .metalDeck: return String(localized: "Metal deck")
        }
    }

    /// Typical 5 GHz loss through one slab, rounded to the values survey tools
    /// use. Concrete and a metal deck are the two that matter in practice.
    var attenuationDb: Double {
        switch self {
        case .drywall: return 3
        case .wood: return 6
        case .concrete: return 15
        case .metalDeck: return 25
        }
    }

    /// The material whose loss matches a stored number. A floor saved before
    /// materials existed keeps its dB value and still shows a name when it is
    /// one of the presets.
    static func matching(_ attenuationDb: Double?) -> SurveySlabMaterial? {
        guard let attenuationDb else { return nil }
        return allCases.first { abs($0.attenuationDb - attenuationDb) < 0.5 }
    }
}
