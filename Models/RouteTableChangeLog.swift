import Foundation
import LanFiCore

/// One route-table change, recorded when the Network Monitor re-reads the
/// table and finds a route added, removed, or repointed to a new gateway.
struct RouteTableChange: Identifiable, Equatable, Sendable {
    enum Kind: String, Sendable {
        case added
        case removed
        case changed
    }

    let id: UUID
    let at: Date
    let kind: Kind
    let destination: String
    let oldGateway: String?
    let newGateway: String?
    let oldInterface: String?
    let newInterface: String?

    init(
        id: UUID = UUID(),
        at: Date,
        kind: Kind,
        destination: String,
        oldGateway: String? = nil,
        newGateway: String? = nil,
        oldInterface: String? = nil,
        newInterface: String? = nil
    ) {
        self.id = id
        self.at = at
        self.kind = kind
        self.destination = destination
        self.oldGateway = oldGateway
        self.newGateway = newGateway
        self.oldInterface = oldInterface
        self.newInterface = newInterface
    }

    var summary: String {
        switch kind {
        case .added:
            return String(
                format: String(localized: "Route added: %@ via %@ on %@"),
                destination, newGateway ?? "—", newInterface ?? "—")
        case .removed:
            return String(
                format: String(localized: "Route removed: %@ via %@ on %@"),
                destination, oldGateway ?? "—", oldInterface ?? "—")
        case .changed:
            return String(
                format: String(localized: "Route changed: %@ now via %@ on %@"),
                destination, newGateway ?? "—", newInterface ?? "—")
        }
    }
}

/// Diffs two route-table snapshots by destination. A route whose gateway or
/// interface changed is one `changed` entry, not a removal plus an addition,
/// so a default-route switch reads as one line in the log.
enum RouteTableChangeDetector {
    static func diff(
        from old: [NetworkRoute], to new: [NetworkRoute], at date: Date
    ) -> [RouteTableChange] {
        var oldByDestination: [String: NetworkRoute] = [:]
        for route in old { oldByDestination[route.destination] = route }
        var newByDestination: [String: NetworkRoute] = [:]
        for route in new { newByDestination[route.destination] = route }

        var changes: [RouteTableChange] = []
        for destination in Set(oldByDestination.keys).union(newByDestination.keys).sorted() {
            switch (oldByDestination[destination], newByDestination[destination]) {
            case (nil, let added?):
                changes.append(
                    RouteTableChange(
                        at: date, kind: .added, destination: destination,
                        newGateway: added.gateway, newInterface: added.interface))
            case (let removed?, nil):
                changes.append(
                    RouteTableChange(
                        at: date, kind: .removed, destination: destination,
                        oldGateway: removed.gateway, oldInterface: removed.interface))
            case (let before?, let after?)
            where before.gateway != after.gateway || before.interface != after.interface:
                changes.append(
                    RouteTableChange(
                        at: date, kind: .changed, destination: destination,
                        oldGateway: before.gateway, newGateway: after.gateway,
                        oldInterface: before.interface, newInterface: after.interface))
            default:
                continue
            }
        }
        return changes
    }
}

/// The capped, newest-first history the monitor shows under the table. The
/// first read only sets the baseline; an empty table never clears the log.
struct RouteTableChangeLog: Equatable, Sendable {
    static let capacity = 50

    private(set) var entries: [RouteTableChange] = []
    private var baseline: [NetworkRoute]?

    mutating func observe(_ routes: [NetworkRoute], at date: Date) -> [RouteTableChange] {
        guard let baseline else {
            self.baseline = routes
            return []
        }
        guard !routes.isEmpty else { return [] }
        let changes = RouteTableChangeDetector.diff(from: baseline, to: routes, at: date)
        self.baseline = routes
        guard !changes.isEmpty else { return [] }
        entries = Array((changes.reversed() + entries).prefix(Self.capacity))
        return changes
    }
}
