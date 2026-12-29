import CoreWLAN
import Foundation
import LanFiCore

/// Lists the Wi-Fi networks saved in System Settings.
///
/// `networksetup -listpreferredwirelessnetworks` is a documented, public utility
/// that prints names only — no passwords, no Keychain access, no private APIs.
struct KnownNetworksService {
    struct Snapshot: Equatable {
        let interface: String
        let readAt: Date
        let networks: [KnownNetwork]
    }

    func preferredNetworks(
        interfaceName: String? = nil,
        run: (String, [String]) throws -> ChildProcessIO.Result = ChildProcessIO.run
    ) throws -> Snapshot {
        let name = interfaceName ?? CWWiFiClient.shared().interface()?.interfaceName ?? "en0"
        let result = try run(
            "/usr/sbin/networksetup", ["-listpreferredwirelessnetworks", name])
        return Snapshot(interface: name, readAt: Date(), networks: try Self.parse(result))
    }

    static func export(_ rows: [KnownNetworkRow], to url: URL) throws {
        let data =
            url.pathExtension.lowercased() == "json"
            ? KnownNetworksAnalysis.json(rows: rows)
            : Data(KnownNetworksAnalysis.csv(rows: rows).utf8)
        try data.write(to: url, options: .atomic)
    }

    static func parse(_ result: ChildProcessIO.Result) throws -> [KnownNetwork] {
        guard result.status == 0 else { throw CocoaError(.fileReadUnknown) }
        return KnownNetworksParser.parse(result.text).map(KnownNetwork.init(ssid:))
    }
}
