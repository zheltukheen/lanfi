import Foundation

/// A dotted-quad IPv4 address stored as one big-endian integer.
public struct IPv4Address: Equatable, Comparable, CustomStringConvertible, Sendable {
    public let value: UInt32

    public init(_ value: UInt32) {
        self.value = value
    }

    public init?(_ string: String) {
        let parts = string.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return nil }
        var result: UInt32 = 0
        for part in parts {
            guard let octet = UInt8(part), !part.isEmpty else { return nil }
            result = (result << 8) | UInt32(octet)
        }
        self.value = result
    }

    public static func < (lhs: IPv4Address, rhs: IPv4Address) -> Bool {
        lhs.value < rhs.value
    }

    public var description: String {
        [
            String((value >> 24) & 0xff),
            String((value >> 16) & 0xff),
            String((value >> 8) & 0xff),
            String(value & 0xff),
        ].joined(separator: ".")
    }
}

public struct SubnetInfo: Equatable, Sendable {
    public let network: IPv4Address
    public let broadcast: IPv4Address
    public let netmask: IPv4Address
    public let prefixLength: Int
    public let firstUsable: IPv4Address?
    public let lastUsable: IPv4Address?
    public let totalAddresses: Int64
    public let usableHosts: Int64

    public init(
        network: IPv4Address, broadcast: IPv4Address, netmask: IPv4Address, prefixLength: Int,
        firstUsable: IPv4Address?, lastUsable: IPv4Address?, totalAddresses: Int64,
        usableHosts: Int64
    ) {
        self.network = network
        self.broadcast = broadcast
        self.netmask = netmask
        self.prefixLength = prefixLength
        self.firstUsable = firstUsable
        self.lastUsable = lastUsable
        self.totalAddresses = totalAddresses
        self.usableHosts = usableHosts
    }

    public var wildcard: IPv4Address {
        IPv4Address(~netmask.value)
    }

    public var cidr: String {
        "\(network)/\(prefixLength)"
    }
}

public enum SubnetCalculator {
    /// Accepts `192.168.1.10/24` or `192.168.1.10 255.255.255.0`.
    public static func parse(_ raw: String) -> SubnetInfo? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.contains("/") { return parseCIDR(trimmed) }
        let parts = trimmed.split(whereSeparator: \.isWhitespace)
        guard parts.count == 2,
            let address = IPv4Address(String(parts[0])),
            let mask = IPv4Address(String(parts[1])),
            let prefix = netmaskPrefix(mask)
        else { return nil }
        return subnet(address: address, prefixLength: prefix)
    }

    public static func netmaskPrefix(_ mask: IPv4Address) -> Int? {
        let inverted = ~mask.value
        guard inverted & (inverted &+ 1) == 0 else { return nil }
        return mask.value.nonzeroBitCount
    }

    /// Parses `192.168.1.10/24` (a host address plus prefix) and returns the
    /// subnet it belongs to.
    public static func parseCIDR(_ raw: String) -> SubnetInfo? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: "/", omittingEmptySubsequences: false)
        guard parts.count == 2,
            let address = IPv4Address(String(parts[0])),
            let prefix = Int(parts[1]),
            (0...32).contains(prefix)
        else { return nil }
        return subnet(address: address, prefixLength: prefix)
    }

    public static func subnet(address: IPv4Address, prefixLength: Int) -> SubnetInfo? {
        guard (0...32).contains(prefixLength) else { return nil }

        let mask: UInt32 = prefixLength == 0 ? 0 : ~UInt32(0) << UInt32(32 - prefixLength)
        let networkValue = address.value & mask
        let broadcastValue = networkValue | ~mask
        let total = Int64(1) << Int64(32 - prefixLength)

        let first: IPv4Address?
        let last: IPv4Address?
        let usable: Int64
        switch prefixLength {
        case 32:
            first = IPv4Address(networkValue)
            last = IPv4Address(networkValue)
            usable = 1
        case 31:
            first = IPv4Address(networkValue)
            last = IPv4Address(broadcastValue)
            usable = 2
        default:
            first = IPv4Address(networkValue + 1)
            last = IPv4Address(broadcastValue - 1)
            usable = total - 2
        }

        return SubnetInfo(
            network: IPv4Address(networkValue),
            broadcast: IPv4Address(broadcastValue),
            netmask: IPv4Address(mask),
            prefixLength: prefixLength,
            firstUsable: first,
            lastUsable: last,
            totalAddresses: total,
            usableHosts: usable
        )
    }
}
