import Foundation

/// P2 — every protocol decode carries the draft it was written against, so a
/// capture analysed months apart can be compared honestly. LanFi decodes
/// 802.11be/EHT and the 802.11bn UHR elements that Draft 2.0 documents; a draft
/// field is shown with its raw bytes, never as a final field.
struct ProtocolDecoderVersion: Equatable, Comparable {
    let standard: String
    let draft: String
    let decoder: String

    static let current = ProtocolDecoderVersion(
        standard: "802.11bn", draft: "D2.0", decoder: "LanFi 1")

    var shortLabel: String { "\(standard) \(draft) · decoder \(decoder)" }

    /// Shown in the protocol inspector only when the network is Wi-Fi 7, the
    /// newest generation with a published decoder.
    static func note(for generation: WiFiStandard) -> String? {
        switch generation {
        case .mode11be:
            return
                "Decoded as 802.11be/EHT; 802.11bn UHR elements (151–159) are read against Draft \(current.draft) and keep their raw bytes while the draft moves."
        default:
            return nil
        }
    }

    static func < (left: ProtocolDecoderVersion, right: ProtocolDecoderVersion) -> Bool {
        (left.standard, left.draft, left.decoder) < (right.standard, right.draft, right.decoder)
    }
}
