import Foundation
import LanFiCore

/// What reading the radio back after a channel hop says about that hop.
///
/// On a few new Macs (Apple N1 Wi-Fi chip in MacBook Pro M5 Pro/Max and
/// MacBook Air M5, A18 Pro in MacBook Neo, macOS Tahoe) `setChannel` succeeds
/// while the interface keeps listening on the previous channel. A capture from
/// that state is plausible but describes the wrong channel, so the passive scan
/// compares the requested channel with the one the interface reports.
enum PassiveScanChannelVerdict: Equatable {
    case tuned
    /// The channel is not in the interface's supported list.
    case channelUnsupported
    /// The interface reports another channel or band than the one requested.
    case didNotTake(actualChannel: Int, actualBand: WiFiBand)
    /// The interface would not report a channel, so the hop cannot be verified.
    case unreadable
}

enum PassiveScanChannelCheck {
    static func verdict(
        plannedChannel: Int,
        plannedBand: WiFiBand,
        actualChannel: Int?,
        actualBand: WiFiBand
    ) -> PassiveScanChannelVerdict {
        guard let actualChannel, actualChannel > 0 else { return .unreadable }
        // A band may be unreadable in monitor mode; the channel number alone is
        // then the best evidence there is, and it is still worth comparing.
        let bandMatches = actualBand == .unknown || actualBand == plannedBand
        if actualChannel == plannedChannel && bandMatches { return .tuned }
        return .didNotTake(actualChannel: actualChannel, actualBand: actualBand)
    }
}
