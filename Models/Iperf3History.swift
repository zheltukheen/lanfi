import Foundation

struct Iperf3Measurement: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    let host: String
    let port: UInt16
    let direction: Iperf3Direction
    let headlineMegabitsPerSecond: Double?
    let testedAt: Date

    init(
        id: UUID = UUID(),
        host: String,
        port: UInt16,
        direction: Iperf3Direction,
        headlineMegabitsPerSecond: Double?,
        testedAt: Date
    ) {
        self.id = id
        self.host = host
        self.port = port
        self.direction = direction
        self.headlineMegabitsPerSecond = headlineMegabitsPerSecond
        self.testedAt = testedAt
    }

    init(report: Iperf3Report) {
        self.init(
            host: report.host,
            port: report.port,
            direction: report.direction,
            headlineMegabitsPerSecond: report.headlineMegabitsPerSecond,
            testedAt: report.testedAt
        )
    }
}

struct Iperf3Server: Codable, Identifiable, Equatable, Sendable {
    let id: UUID
    let name: String
    let host: String
    let port: UInt16

    init(id: UUID = UUID(), name: String, host: String, port: UInt16) {
        self.id = id
        self.name = name
        self.host = host
        self.port = port
    }
}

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
