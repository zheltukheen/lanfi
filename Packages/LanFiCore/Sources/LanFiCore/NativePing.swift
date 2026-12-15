import Foundation

/// Result of one ping run.
public struct PingResult: Equatable, Sendable {
    public let transmitted: Int
    public let received: Int
    public let packetLossPercent: Double
    public let minMilliseconds: Double?
    public let averageMilliseconds: Double?
    public let maxMilliseconds: Double?
    public let standardDeviationMilliseconds: Double?

    public init(
        transmitted: Int, received: Int, packetLossPercent: Double, minMilliseconds: Double?,
        averageMilliseconds: Double?, maxMilliseconds: Double?,
        standardDeviationMilliseconds: Double?
    ) {
        self.transmitted = transmitted
        self.received = received
        self.packetLossPercent = packetLossPercent
        self.minMilliseconds = minMilliseconds
        self.averageMilliseconds = averageMilliseconds
        self.maxMilliseconds = maxMilliseconds
        self.standardDeviationMilliseconds = standardDeviationMilliseconds
    }
}

/// P2 — ICMP echo without spawning `/sbin/ping`. macOS may withdraw Local
/// Network access from child processes, so the diagnostics transport builds
/// and parses the echo itself on an unprivileged datagram ICMP socket.
public enum ICMPEcho {
    public static let echoRequestType: UInt8 = 8
    public static let echoReplyType: UInt8 = 0

    /// 8-byte ICMP header plus payload, checksum filled in.
    public static func request(identifier: UInt16, sequence: UInt16, payload: [UInt8]) -> [UInt8] {
        var bytes: [UInt8] = [
            echoRequestType, 0, 0, 0,
            UInt8(identifier >> 8), UInt8(identifier & 0xFF),
            UInt8(sequence >> 8), UInt8(sequence & 0xFF),
        ]
        bytes.append(contentsOf: payload)
        let sum = checksum(bytes)
        bytes[2] = UInt8(sum >> 8)
        bytes[3] = UInt8(sum & 0xFF)
        return bytes
    }

    /// RFC 1071 one's-complement sum over 16-bit words.
    public static func checksum(_ bytes: [UInt8]) -> UInt16 {
        var sum: UInt32 = 0
        var index = 0
        while index + 1 < bytes.count {
            sum &+= UInt32(bytes[index]) << 8 | UInt32(bytes[index + 1])
            index += 2
        }
        if index < bytes.count {
            sum &+= UInt32(bytes[index]) << 8
        }
        while sum >> 16 != 0 {
            sum = (sum & 0xFFFF) &+ (sum >> 16)
        }
        return UInt16(~sum & 0xFFFF)
    }

    public struct Reply: Equatable, Sendable {
        public let type: UInt8
        public let identifier: UInt16
        public let sequence: UInt16

        public init(type: UInt8, identifier: UInt16, sequence: UInt16) {
            self.type = type
            self.identifier = identifier
            self.sequence = sequence
        }
    }

    /// Reads the ICMP header of a received datagram.
    ///
    /// Some macOS releases return the IPv4 header on an unprivileged datagram
    /// ICMP socket instead of stripping it, so the reply used to look like a
    /// request (`0x45` in byte 0) and every ping was counted as lost. Skip the
    /// IP header when it is present and handle both shapes.
    public static func parseReply(_ bytes: [UInt8]) -> Reply? {
        guard bytes.count >= 8 else { return nil }
        var offset = 0
        if bytes[0] >> 4 == 4 {
            let headerLength = Int(bytes[0] & 0x0F) * 4
            guard headerLength >= 20, bytes.count >= headerLength + 8 else { return nil }
            offset = headerLength
        }
        guard bytes[offset] == echoReplyType else { return nil }
        return Reply(
            type: bytes[offset],
            identifier: UInt16(bytes[offset + 4]) << 8 | UInt16(bytes[offset + 5]),
            sequence: UInt16(bytes[offset + 6]) << 8 | UInt16(bytes[offset + 7])
        )
    }

    /// RTT statistics for the replies that matched our identifier and sequence.
    public static func statistics(sent: Int, roundTrips: [Double]) -> PingResult? {
        guard sent > 0 else { return nil }
        let received = roundTrips.count
        let average = received > 0 ? roundTrips.reduce(0, +) / Double(received) : nil
        let deviation: Double? = average.map { mean in
            let variance = roundTrips.reduce(0) { $0 + pow($1 - mean, 2) } / Double(received)
            return sqrt(variance)
        }
        return PingResult(
            transmitted: sent,
            received: received,
            packetLossPercent: Double(sent - received) / Double(sent) * 100,
            minMilliseconds: roundTrips.min(),
            averageMilliseconds: average,
            maxMilliseconds: roundTrips.max(),
            standardDeviationMilliseconds: deviation
        )
    }
}
