import CoreWLAN
import Foundation
import LanFiCore

/// Lists the Wi-Fi networks saved in System Settings.
///
/// `networksetup -listpreferredwirelessnetworks` is a documented, public utility
/// that prints names only — no passwords, no Keychain access, no private APIs.
struct KnownNetworksService {
    func preferredNetworks(interfaceName: String? = nil) -> [KnownNetwork] {
        let name = interfaceName ?? CWWiFiClient.shared().interface()?.interfaceName ?? "en0"
        guard
            let result = try? ChildProcessIO.run(
                "/usr/sbin/networksetup", ["-listpreferredwirelessnetworks", name]),
            result.status == 0
        else { return [] }
        return KnownNetworksParser.parse(result.text).map(KnownNetwork.init(ssid:))
    }
}
