import CoreWLAN

/// One CoreWLAN → app band mapping. Four services used to carry their own copy
/// of this three-case switch (scanner, spectrum capabilities, passive scan and
/// live capture); a band added or renamed in CoreWLAN must not need four edits.
extension WiFiBand {
    /// `nil` when CoreWLAN does not report a band at all, so callers can keep
    /// "unknown" and "not advertised" apart.
    init?(channelBand: CWChannelBand?) {
        switch channelBand {
        case .band2GHz: self = .band24
        case .band5GHz: self = .band5
        case .band6GHz: self = .band6
        default: return nil
        }
    }
}
