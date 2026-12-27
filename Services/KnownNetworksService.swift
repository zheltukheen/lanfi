import CoreWLAN
import Foundation
import LanFiCore

/// Lists the Wi-Fi networks saved in System Settings.
///
/// `networksetup -listpreferredwirelessnetworks` is a documented, public utility
/// that prints names only — no passwords, no Keychain access, no private APIs.
struct KnownNetworksService {
    func preferredNetworks(interfaceName: String? = nil) throws -> [KnownNetwork] {
        let name = interfaceName ?? CWWiFiClient.shared().interface()?.interfaceName ?? "en0"
        let result = try ChildProcessIO.run(
            "/usr/sbin/networksetup", ["-listpreferredwirelessnetworks", name])
        return try Self.parse(result)
    }

    static func parse(_ result: ChildProcessIO.Result) throws -> [KnownNetwork] {
        guard result.status == 0 else { throw CocoaError(.fileReadUnknown) }
        return KnownNetworksParser.parse(result.text).map(KnownNetwork.init(ssid:))
    }
}
