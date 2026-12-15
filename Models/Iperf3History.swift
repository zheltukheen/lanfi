import Foundation
import LanFiCore

struct Iperf3HistoryStore: Sendable {
    let fileURL: URL

    init(fileURL: URL? = nil) {
        self.fileURL =
            fileURL ?? LanFiPaths.support().appendingPathComponent("iperf3-history.json")
    }

    private var file: LocalJSONFile<[Iperf3Measurement]> {
        LocalJSONFile(url: fileURL, dates: .iso8601, pretty: true)
    }

    /// A missing file is an empty history; a malformed one still throws.
    func load() throws -> [Iperf3Measurement] { try file.read() ?? [] }

    func save(_ measurements: [Iperf3Measurement]) throws { try file.write(measurements) }

    func clear() { file.clear() }
}
