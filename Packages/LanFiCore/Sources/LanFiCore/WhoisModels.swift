import Foundation

public struct WhoisEvent: Identifiable, Equatable, Sendable {
    public let id: String
    public let action: String
    public let date: Date?

    public init(action: String, date: Date?) {
        self.id = "\(action)-\(date?.timeIntervalSince1970 ?? 0)"
        self.action = action
        self.date = date
    }
}

public struct WhoisReport: Equatable, Sendable {
    public let query: String
    public let objectType: String
    public let name: String
    public let handle: String?
    public let registrar: String?
    public let statuses: [String]
    public let events: [WhoisEvent]
    public let nameservers: [String]

    public init(
        query: String, objectType: String, name: String, handle: String?, registrar: String?,
        statuses: [String], events: [WhoisEvent], nameservers: [String]
    ) {
        self.query = query
        self.objectType = objectType
        self.name = name
        self.handle = handle
        self.registrar = registrar
        self.statuses = statuses
        self.events = events
        self.nameservers = nameservers
    }

    public var registrationDate: Date? { date(for: "registration") }
    public var expirationDate: Date? { date(for: "expiration") }
    public var lastChangedDate: Date? { date(for: "last changed") ?? date(for: "last update") }

    private func date(for action: String) -> Date? {
        events.first { $0.action.localizedCaseInsensitiveContains(action) }?.date
    }
}

public enum WhoisError: Error, Equatable, LocalizedError {
    case invalidTarget
    case notFound
    case httpStatus(Int)
    case invalidResponse
    case server(String)

    public var errorDescription: String? {
        switch self {
        case .invalidTarget:
            return "Enter a domain or IP address."
        case .notFound:
            return "No registration record was found for this domain or IP address."
        case .httpStatus(let status):
            return "RDAP returned HTTP \(status)."
        case .invalidResponse:
            return "RDAP returned an unexpected response."
        case .server(let message):
            return message
        }
    }
}
