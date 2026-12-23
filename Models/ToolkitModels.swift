import Foundation
import LanFiCore

// MARK: - DNS

extension DNSRecordType {
    var label: String {
        switch self {
        case .a: return String(localized: "A")
        case .ns: return String(localized: "NS")
        case .cname: return String(localized: "CNAME")
        case .soa: return String(localized: "SOA")
        case .ptr: return String(localized: "PTR")
        case .mx: return String(localized: "MX")
        case .txt: return String(localized: "TXT")
        case .aaaa: return String(localized: "AAAA")
        case .srv: return String(localized: "SRV")
        case .caa: return String(localized: "CAA")
        }
    }

    static func fromLabel(_ label: String) -> DNSRecordType? {
        let upper = label.uppercased()
        return allCases.first { $0.label == upper }
    }
}

// MARK: - Ports

extension PortState {
    var label: String {
        switch self {
        case .open: return String(localized: "Open port")
        case .closed: return String(localized: "Closed")
        case .filtered: return String(localized: "Filtered")
        }
    }
}
