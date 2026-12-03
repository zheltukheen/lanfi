import Foundation

/// Local, account-free storage for the device inventory, next to the scan
/// exports under Application Support.
final class DeviceShelfStore {
    private struct Payload: Codable {
        var version: Int
        var devices: [ShelfDevice]
    }

    private let file: LocalJSONFile<Payload>

    init(directory: URL? = nil) {
        file = LocalJSONFile(
            url: LanFiPaths.support(override: directory).appendingPathComponent("device-shelf.json"),
            dates: .iso8601,
            pretty: true)
    }

    var path: String { file.path }

    func load() -> [ShelfDevice] {
        file.load()?.devices ?? []
    }

    func save(_ devices: [ShelfDevice]) {
        file.save(Payload(version: 1, devices: devices))
    }
}
