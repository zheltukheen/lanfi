import CoreWLAN
import Foundation
import Network
import LanFiCore

/// Runs the three permission-related observations without changing any system
/// setting. The local-network probe uses Bonjour and waits a short time; it
/// reports a policy denial when macOS gives one, otherwise unknown.
enum PermissionDoctorService {
    static func run() async -> PermissionDoctorReport {
        let location = await MainActor.run { () -> PermissionDoctor.LocationStatus in
            let access = LocationAccessCenter.shared
            access.refresh()
            switch access.state {
            case .granted: return .granted
            case .denied: return .denied
            case .undecided: return .undecided
            }
        }
        async let local = LocalNetworkProbe.run()
        async let wifi = Task.detached(priority: .utility) {
            WiFiAPIProbe.run()
        }.value
        return PermissionDoctor.evaluate(
            location: location,
            localNetwork: await local,
            wifi: await wifi,
            at: Date())
    }
}

private enum LocalNetworkProbe {
    /// DNS-SD's `kDNSServiceErr_PolicyDenied` (-65570) from dns_sd.h.
    private static let policyDeniedCode: Int32 = -65570

    static func run(timeout: TimeInterval = 2.5) async -> PermissionDoctor.LocalNetworkStatus {
        await withCheckedContinuation { continuation in
            let queue = DispatchQueue(label: "LanFi.PermissionDoctor.LocalNetwork")
            let browser = NWBrowser(
                for: .bonjour(type: "_services._dns-sd._udp", domain: nil),
                using: NWParameters())
            var finished = false
            let finish: (PermissionDoctor.LocalNetworkStatus) -> Void = { status in
                queue.async {
                    guard !finished else { return }
                    finished = true
                    browser.cancel()
                    continuation.resume(returning: status)
                }
            }
            browser.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    finish(.available)
                case .failed(let error):
                    if case .dns(let code) = error, Int32(code) == policyDeniedCode {
                        finish(.policyDenied)
                    } else {
                        finish(.inconclusive)
                    }
                case .cancelled:
                    finish(.inconclusive)
                default:
                    break
                }
            }
            browser.start(queue: queue)
            queue.asyncAfter(deadline: .now() + timeout) {
                finish(.inconclusive)
            }
        }
    }
}

private enum WiFiAPIProbe {
    static func run() -> PermissionDoctor.WiFiStatus {
        let client = CWWiFiClient.shared()
        let names = (client.interfaceNames() ?? []).sorted()
        guard !names.isEmpty else { return .noInterface }
        let preferred = UserDefaults.standard.string(forKey: AppSettingsKey.wifiInterface.rawValue)
        let name = preferred.flatMap { names.contains($0) ? $0 : nil } ?? names[0]
        guard let interface = client.interface(withName: name) else {
            return .error(String(format: String(localized: "no interface named %@"), name))
        }
        return .available(
            interfaceName: interface.interfaceName ?? name,
            isPoweredOn: interface.powerOn(),
            ssidReadable: interface.ssid() != nil
        )
    }
}
