import Foundation

import Foundation

public struct Iperf3Measurement: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let host: String
    public let port: UInt16
    public let direction: Iperf3Direction
    public let headlineMegabitsPerSecond: Double?
    public let testedAt: Date

    public init(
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

    public init(report: Iperf3Report) {
        self.init(
            host: report.host,
            port: report.port,
            direction: report.direction,
            headlineMegabitsPerSecond: report.headlineMegabitsPerSecond,
            testedAt: report.testedAt
        )
    }
}

public struct Iperf3Server: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let name: String
    public let host: String
    public let port: UInt16

    public init(id: UUID = UUID(), name: String, host: String, port: UInt16) {
        self.id = id
        self.name = name
        self.host = host
        self.port = port
    }
}
