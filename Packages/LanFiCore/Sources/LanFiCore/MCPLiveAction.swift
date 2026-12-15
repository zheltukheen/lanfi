import Foundation

/// Live MCP actions ask the running app to do something, instead of reading a
/// snapshot. They travel through a small file mailbox under Application
/// Support: the CLI writes a request, the app watches the inbox, executes it on
/// its view models and writes a response. No socket is opened and nothing
/// leaves the Mac.
public enum MCPLiveAction: String, Codable, CaseIterable, Sendable {
    case scanNow = "scan_now"
    case startCapture = "start_capture"
    case surveySample = "survey_sample"

    public var title: String {
        switch self {
        case .scanNow: return "Scan now"
        case .startCapture: return "Start capture"
        case .surveySample: return "Survey sample"
        }
    }
}

public struct MCPLiveActionRequest: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let action: MCPLiveAction
    public var arguments: [String: String]
    public let createdAt: Date

    public init(
        id: UUID = UUID(), action: MCPLiveAction, arguments: [String: String] = [:],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.action = action
        self.arguments = arguments
        self.createdAt = createdAt
    }
}

public struct MCPLiveActionResponse: Codable, Equatable, Sendable {
    public let id: UUID
    public let action: MCPLiveAction
    public let ok: Bool
    public let message: String
    public var payload: [String: String]

    public init(
        id: UUID, action: MCPLiveAction, ok: Bool, message: String,
        payload: [String: String] = [:]
    ) {
        self.id = id
        self.action = action
        self.ok = ok
        self.message = message
        self.payload = payload
    }
}
