import Foundation

public enum SignalDisplayMode: String, CaseIterable, Identifiable, Sendable {
    case dbm = "dBm"
    case percent = "%"
    public var id: String { rawValue }
}
