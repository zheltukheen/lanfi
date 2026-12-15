import Foundation

/// What a LanFi block rule matches.
///
/// LanFi has no kernel extension or root helper: a rule marks matching sockets
/// and lets the user terminate their owning processes. It is deliberately
/// called a block rule, not a packet filter, so the screen never claims to do
/// something macOS has not actually enforced.
public enum BlockRuleScope: String, CaseIterable, Identifiable, Codable, Equatable, Sendable {
    case application
    case process
    case pid
    case remoteHost
    case port
    case user

    public var id: String { rawValue }
}

public struct ConnectionBlockRule: Identifiable, Codable, Equatable, Sendable {
    public let id: UUID
    public var scope: BlockRuleScope
    public var value: String
    public var note: String?
    public var createdAt: Date
    /// A disabled rule stays in the list and keeps its place, but no longer
    /// matches sockets. Pausing a rule used to mean deleting it and typing it
    /// again after the experiment.
    public var isEnabled: Bool

    public init(
        id: UUID = UUID(), scope: BlockRuleScope, value: String, note: String? = nil,
        createdAt: Date = Date(), isEnabled: Bool = true
    ) {
        self.id = id
        self.scope = scope
        self.value = value
        self.note = note
        self.createdAt = createdAt
        self.isEnabled = isEnabled
    }

    private enum CodingKeys: String, CodingKey {
        case id, scope, value, note, createdAt, isEnabled
    }

    /// Rules written before `isEnabled` existed must keep loading, so the flag
    /// decodes as on rather than failing the whole file.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(UUID.self, forKey: .id)
        scope = try container.decode(BlockRuleScope.self, forKey: .scope)
        value = try container.decode(String.self, forKey: .value)
        note = try container.decodeIfPresent(String.self, forKey: .note)
        createdAt = try container.decodeIfPresent(Date.self, forKey: .createdAt) ?? Date()
        isEnabled = try container.decodeIfPresent(Bool.self, forKey: .isEnabled) ?? true
    }

    public var displayValue: String { value.isEmpty ? "—" : value }
}

/// What a row offers when it is turned into a rule.
///
/// Sockets know the endpoints and the owner; traffic rows only know the
/// process and its PID. Missing facts stay nil, and the shared action list
/// hides the buttons that cannot be built, so the two screens never grow two
/// slightly different menus.
public struct ConnectionRuleActionTarget: Equatable, Sendable {
    public init(
        application: String, process: String, pid: Int?, port: String?, host: String?, user: String?, note: String
    ) {
        self.application = application
        self.process = process
        self.pid = pid
        self.port = port
        self.host = host
        self.user = user
        self.note = note
    }

    public let application: String
    public let process: String
    public let pid: Int?
    public let port: String?
    public let host: String?
    public let user: String?
    public let note: String

    /// The most specific match the row can offer: peer address, then port,
    /// then the application. The editor still lets the scope be changed.
    public var preferredScope: BlockRuleScope {
        if host != nil { return .remoteHost }
        if port != nil { return .port }
        return .application
    }

    public var preferredValue: String { host ?? port ?? application }
}
