import Foundation
import LanFiCore

/// G3b: a sensor found on the local network, offered to the sensor editor. It is
/// never saved on its own — manual entry stays the source of truth, and the
/// discovered host and name only save the typing.
struct DiscoveredSensor: Identifiable, Equatable {
    let id: String
    let name: String
    let host: String
    let port: Int
    let detail: String
    /// WLAN Pi images ship this account; other boxes leave the field empty.
    let suggestedUser: String?
}

enum SensorDiscoveryService {
    /// Scans the primary interface's subnet for hosts with SSH open. The scan
    /// also reads Bonjour and the ARP table, so a WLAN Pi that advertises
    /// `_ssh._tcp` arrives with its own name instead of a bare address.
    static func discover() async -> [DiscoveredSensor] {
        let scanner = LANScannerService(probePorts: [22])
        guard let scan = try? await scanner.scan(knownMACs: [], guardEnabled: false) else {
            return []
        }
        return sensors(in: scan)
    }

    /// Split out so the filtering rules are testable without a live network.
    static func sensors(in scan: LANScanResult) -> [DiscoveredSensor] {
        scan.devices
            .filter { !$0.isThisMac }
            .filter { device in
                device.openPorts.contains(22)
                    || device.services.contains {
                        $0.localizedCaseInsensitiveContains("ssh")
                    }
            }
            .map { device in
                let model = device.model ?? device.manufacturer
                let name = device.hostname ?? model ?? device.ip
                var parts = [String(localized: "SSH port 22 open")]
                if let model, model != name { parts.append(model) }
                return DiscoveredSensor(
                    id: device.ip,
                    name: name,
                    host: device.ip,
                    port: 22,
                    detail: parts.joined(separator: " · "),
                    suggestedUser: suggestedUser(name: name, model: model))
            }
            .sorted { (IPv4Address($0.host)?.value ?? 0) < (IPv4Address($1.host)?.value ?? 0) }
    }

    /// A WLAN Pi names itself `wlanpi` (or its model does); anything else keeps
    /// the field empty so the user is not nudged into a wrong account.
    private static func suggestedUser(name: String, model: String?) -> String? {
        if name.localizedCaseInsensitiveContains("wlanpi") { return "wlanpi" }
        if let model, model.localizedCaseInsensitiveContains("wlanpi") { return "wlanpi" }
        return nil
    }
}
