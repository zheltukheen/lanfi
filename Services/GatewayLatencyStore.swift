import Foundation

/// Persists the bounded gateway-latency history next to `monitor.json`.
final class GatewayLatencyStore {
    private let file: LocalJSONFile<GatewayLatencyBaseline>

    init(directory: URL? = nil) {
        file = LocalJSONFile(
            url: LanFiPaths.support(override: directory)
                .appendingPathComponent("gateway-latency.json"))
    }

    func load() -> GatewayLatencyBaseline {
        file.load() ?? GatewayLatencyBaseline()
    }

    func save(_ baseline: GatewayLatencyBaseline) {
        file.save(baseline)
    }

    func clear() {
        file.clear()
    }
}
