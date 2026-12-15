import Foundation

public enum NetworkGroupMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case none
    case ssid
    case physicalAP
    case band
    case vendor
    case security

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .none: return "None"
        case .ssid: return "SSID"
        case .physicalAP: return "Access point"
        case .band: return "Band"
        case .vendor: return "Vendor"
        case .security: return "Security"
        }
    }
}
