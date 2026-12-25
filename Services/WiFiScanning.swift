import Foundation

/// What the analyzer asked the scanner to do. Part of the scan token: a result
/// is published only while the requested interface, mode and generation still
/// match the current workspace.
struct ScanContext: Sendable, Equatable {
    enum Intent: String, Sendable, Equatable {
        case active
    }

    let interfaceName: String?
    let intent: Intent

    init(interfaceName: String? = nil, intent: Intent = .active) {
        self.interfaceName = interfaceName
        self.intent = intent
    }
}

/// Everything one radio measurement produced. Interface, connected BSSID and
/// timestamp come from the same scan so they cannot drift apart.
struct ScanOutcome: Sendable {
    let networks: [NetworkModel]
    let interfaceName: String?
    let connectedBSSID: String?
    let finishedAt: Date

    init(
        networks: [NetworkModel],
        interfaceName: String? = nil,
        connectedBSSID: String? = nil,
        finishedAt: Date = Date()
    ) {
        self.networks = networks
        self.interfaceName = interfaceName
        self.connectedBSSID = connectedBSSID
        self.finishedAt = finishedAt
    }
}

/// The scan dependency the analyzer needs. `WiFiScanner` is the live CoreWLAN
/// implementation; tests and snapshots can inject a stub without a radio.
protocol WiFiScanning: Sendable {
    func scan() async throws -> [NetworkModel]
    func scan(context: ScanContext) async throws -> ScanOutcome
}

extension WiFiScanning {
    /// Default for test stubs: forward to the legacy method and fill the
    /// context fields without a radio.
    func scan(context: ScanContext) async throws -> ScanOutcome {
        let networks = try await scan()
        return ScanOutcome(
            networks: networks,
            interfaceName: context.interfaceName,
            connectedBSSID: nil,
            finishedAt: Date())
    }
}

extension WiFiScanner: WiFiScanning {}
