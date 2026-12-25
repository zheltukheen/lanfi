import CoreWLAN
import Foundation

/// Reads the SSID/BSSID the Mac is associated with right before a speed test,
/// so history can be grouped per network. Names are only available when
/// Location Services is granted; without it the test is simply unattributed.
enum ThroughputNetworkSampler {
    static func current() -> SpeedTestNetwork? {
        guard let interface = CWWiFiClient.shared().interface() else { return nil }
        let ssid = interface.ssid() ?? ""
        let bssid = interface.bssid()?.uppercased()
        guard !ssid.isEmpty || bssid != nil else { return nil }
        let channel = interface.wlanChannel()
        let band: WiFiBand? =
            switch channel?.channelBand {
            case .band2GHz: .band24
            case .band5GHz: .band5
            case .band6GHz: .band6
            default: nil
            }
        return SpeedTestNetwork(
            ssid: ssid, bssid: bssid, interface: interface.interfaceName, band: band,
            channel: channel?.channelNumber)
    }
}
