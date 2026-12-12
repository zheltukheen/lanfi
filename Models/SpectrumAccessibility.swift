import Foundation

extension Array where Element == NetworkModel {
    /// One point per channel for the VoiceOver audio graph: the strongest
    /// network on each channel, ordered by frequency. Networks on the same
    /// channel share one peak in the graph, so a busy channel stays one
    /// point instead of a stack of near-identical ones.
    var channelStrongestPoints: [NetworkModel] {
        var strongest: [Int: NetworkModel] = [:]
        for network in self {
            if let current = strongest[network.channel], current.signal >= network.signal {
                continue
            }
            strongest[network.channel] = network
        }
        return strongest.values.sorted { lhs, rhs in
            if lhs.spectrumFrequencyMHz == rhs.spectrumFrequencyMHz {
                return lhs.channel < rhs.channel
            }
            return lhs.spectrumFrequencyMHz < rhs.spectrumFrequencyMHz
        }
    }
}

extension NetworkModel {
    /// Frequency for the spectrum audio graph: the measured center
    /// frequency when present, else the lower edge of the channel width
    /// derived from the channel number, in MHz.
    var spectrumFrequencyMHz: Double {
        if let centerFrequency, centerFrequency > 0 {
            return Double(centerFrequency)
        }
        let lowerMHz: Double
        switch band {
        case .band24: lowerMHz = 2407
        case .band5: lowerMHz = 5000
        case .band6: lowerMHz = 5952
        case .unknown:
            if channel <= 14 { lowerMHz = 2407 } else if channel <= 196 { lowerMHz = 5000 } else { lowerMHz = 5952 }
        }
        return lowerMHz + Double(max(channel - 1, 0)) * 5
    }
}
