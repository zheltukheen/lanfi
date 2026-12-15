import Foundation

public enum InterfaceKind: String, Codable, CaseIterable, Identifiable, Sendable {
    case wifi
    case ethernet
    case bridge
    case tunnel
    case loopback
    case awdl
    case cellular
    case other

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .wifi: return "Wi-Fi"
        case .ethernet: return "Ethernet"
        case .bridge: return "Bridge"
        case .tunnel: return "Tunnel / VPN"
        case .loopback: return "Loopback"
        case .awdl: return "AWDL"
        case .cellular: return "Cellular"
        case .other: return "Other"
        }
    }

    public var systemImage: String {
        switch self {
        case .wifi: return "wifi"
        case .ethernet: return "cable.connector"
        case .bridge: return "arrow.triangle.branch"
        case .tunnel: return "lock.shield"
        case .loopback: return "arrow.triangle.2.circlepath"
        case .awdl: return "dot.radiowaves.left.and.right"
        case .cellular: return "antenna.radiowaves.left.and.right"
        case .other: return "network"
        }
    }

    public var category: String {
        switch self {
        case .wifi, .ethernet, .cellular: return "Physical"
        case .tunnel: return "Virtual & VPN"
        case .bridge: return "Bridges"
        case .awdl: return "Peer-to-peer"
        case .loopback: return "Local"
        case .other: return "Other"
        }
    }

    public var sortOrder: Int {
        switch self {
        case .wifi: return 0
        case .ethernet: return 1
        case .cellular: return 2
        case .bridge: return 3
        case .tunnel: return 4
        case .awdl: return 5
        case .loopback: return 6
        case .other: return 7
        }
    }
}

public struct InterfaceAddress: Codable, Equatable, Identifiable, Sendable {
    public init(family: String, address: String, prefixLength: Int?) {
        self.family = family
        self.address = address
        self.prefixLength = prefixLength
    }

    public var id: String { "\(family)-\(address)" }
    public let family: String
    public let address: String
    public let prefixLength: Int?
}

public struct SystemInterface: Identifiable, Equatable, Codable, Sendable {
    public init(
        bsdName: String, displayName: String, kind: InterfaceKind, isUp: Bool, isRunning: Bool,
        isPrimary: Bool, macAddress: String?, mtu: Int?, linkSpeedMbps: Int?,
        ipv4: [InterfaceAddress], ipv6: [InterfaceAddress], rxBytes: UInt64, txBytes: UInt64,
        rxPackets: UInt64, txPackets: UInt64, rxErrors: UInt64, txErrors: UInt64, ssid: String?,
        bssid: String?, rssi: Int?, security: String?, dnsServers: [String], router: String?
    ) {
        self.bsdName = bsdName
        self.displayName = displayName
        self.kind = kind
        self.isUp = isUp
        self.isRunning = isRunning
        self.isPrimary = isPrimary
        self.macAddress = macAddress
        self.mtu = mtu
        self.linkSpeedMbps = linkSpeedMbps
        self.ipv4 = ipv4
        self.ipv6 = ipv6
        self.rxBytes = rxBytes
        self.txBytes = txBytes
        self.rxPackets = rxPackets
        self.txPackets = txPackets
        self.rxErrors = rxErrors
        self.txErrors = txErrors
        self.ssid = ssid
        self.bssid = bssid
        self.rssi = rssi
        self.security = security
        self.dnsServers = dnsServers
        self.router = router
    }

    public var id: String { bsdName }

    public let bsdName: String
    public let displayName: String
    public let kind: InterfaceKind
    public let isUp: Bool
    public let isRunning: Bool
    public let isPrimary: Bool
    public let macAddress: String?
    public let mtu: Int?
    public let linkSpeedMbps: Int?
    public let ipv4: [InterfaceAddress]
    public let ipv6: [InterfaceAddress]
    public let rxBytes: UInt64
    public let txBytes: UInt64
    public let rxPackets: UInt64
    public let txPackets: UInt64
    public let rxErrors: UInt64
    public let txErrors: UInt64
    public let ssid: String?
    public let bssid: String?
    public let rssi: Int?
    public let security: String?
    public let dnsServers: [String]
    public let router: String?

    public var statusLabel: String {
        if !isUp { return "Down" }
        if isRunning { return "Up" }
        return "No carrier"
    }

    public var primaryIPv4: String? { ipv4.first?.address }
    public var primaryIPv6: String? { ipv6.first?.address }

    public var rxLabel: String { ByteCountFormatter.string(fromByteCount: Int64(rxBytes), countStyle: .binary) }
    public var txLabel: String { ByteCountFormatter.string(fromByteCount: Int64(txBytes), countStyle: .binary) }

    public var speedLabel: String? {
        guard let linkSpeedMbps, linkSpeedMbps > 0 else { return nil }
        if linkSpeedMbps >= 1000 {
            return String(format: "%.1f Gbps", Double(linkSpeedMbps) / 1000.0)
        }
        return "\(linkSpeedMbps) Mbps"
    }

    public var wifiSummary: String? {
        guard kind == .wifi else { return nil }
        let name = ssid?.isEmpty == false ? ssid! : "Hidden"
        let signal = rssi.map { " · \($0) dBm" } ?? ""
        return "\(name)\(signal)"
    }
}

public struct InterfacesReport: Equatable, Codable, Sendable {
    public init(
        generatedAt: Date, interfaces: [SystemInterface], primaryInterface: String?,
        dnsServers: [String], router: String?
    ) {
        self.generatedAt = generatedAt
        self.interfaces = interfaces
        self.primaryInterface = primaryInterface
        self.dnsServers = dnsServers
        self.router = router
    }

    public let generatedAt: Date
    public let interfaces: [SystemInterface]
    public let primaryInterface: String?
    public let dnsServers: [String]
    public let router: String?

    public static let empty = InterfacesReport(
        generatedAt: .distantPast,
        interfaces: [],
        primaryInterface: nil,
        dnsServers: [],
        router: nil
    )

    public var upCount: Int { interfaces.filter(\.isUp).count }
    public var physicalCount: Int { interfaces.filter { $0.kind == .wifi || $0.kind == .ethernet }.count }
    public var tunnelCount: Int { interfaces.filter { $0.kind == .tunnel }.count }

    public var grouped: [(String, [SystemInterface])] {
        let groups = Dictionary(grouping: interfaces) { $0.kind.category }
        return groups.keys.sorted { lhs, rhs in
            let left = groups[lhs]?.map(\.kind.sortOrder).min() ?? 99
            let right = groups[rhs]?.map(\.kind.sortOrder).min() ?? 99
            return left < right
        }.map { ($0, groups[$0]?.sorted { $0.kind.sortOrder < $1.kind.sortOrder } ?? []) }
    }
}

public enum InterfaceClassifier {
    public static func kind(name: String, type: String?, hardware: String?) -> InterfaceKind {
        let lower = (type ?? "").lowercased()
        let interface = name.lowercased()
        if lower.contains("ieee80211")
            || interface == "en0" && lower.contains("ethernet") && hardware?.contains("AirPort") == true
        {
            return .wifi
        }
        if lower.contains("80211") || lower.contains("airport") { return .wifi }
        if lower.contains("ethernet") || lower.contains("firewire") { return .ethernet }
        if lower.contains("bridge") || interface.hasPrefix("bridge") { return .bridge }
        if lower.contains("tunnel") || lower.contains("ppp") || lower.contains("ipsec") || lower.contains("l2tp")
            || lower.contains("gre") || interface.hasPrefix("utun") || interface.hasPrefix("ipsec")
        {
            return .tunnel
        }
        if lower.contains("loopback") || interface == "lo0" { return .loopback }
        if interface.hasPrefix("awdl") { return .awdl }
        if lower.contains("wwan") || lower.contains("cellular") || interface.hasPrefix("pdp_ip") { return .cellular }
        if interface.hasPrefix("llw") || interface.hasPrefix("anpi") { return .awdl }
        return .other
    }

    public static func prefixLength(netmask: String) -> Int? {
        let parts = netmask.split(separator: ".").compactMap { Int($0) }
        guard parts.count == 4 else { return nil }
        var bits = 0
        for part in parts {
            bits += part.nonzeroBitCount
        }
        return bits
    }
}
