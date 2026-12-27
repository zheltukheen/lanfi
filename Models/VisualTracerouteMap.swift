import Foundation
import LanFiCore

/// Kind of one pin on the visual traceroute map.
enum VisualRouteNodeKind: Equatable, Sendable {
    case origin
    case hop
    case destination
}

/// One map pin, built from the trace data alone. The map view only draws these
/// values, so the route can be checked without map tiles or a window.
struct VisualRouteNode: Identifiable, Equatable, Sendable {
    let id: String
    let latitude: Double
    let longitude: Double
    let title: String
    let subtitle: String
    let kind: VisualRouteNodeKind
    let band: VisualRouteLatency
    let isCurrent: Bool
    let ttl: Int?
}

/// One reading of the route for the map: pins, legs and the last hop whose
/// location is known. Hops without a location stay in the list and table; they
/// never turn into an invented coordinate on the map.
struct VisualRouteMapSnapshot: Equatable, Sendable {
    let nodes: [VisualRouteNode]
    let links: [VisualRouteLink]
    let lastLocatedHop: VisualTracerouteHop?

    init(
        origin: GeoIPReport?,
        destination: GeoIPReport?,
        hops: [VisualTracerouteHop],
        currentTTL: Int?,
        routeHost: String
    ) {
        let sorted = hops.sorted { $0.id < $1.id }
        var nodes: [VisualRouteNode] = []
        if let origin {
            nodes.append(
                VisualRouteNode(
                    id: "origin",
                    latitude: origin.latitude,
                    longitude: origin.longitude,
                    title: String(localized: "This Mac"),
                    subtitle: origin.locationLine,
                    kind: .origin,
                    band: .unknown,
                    isCurrent: false,
                    ttl: nil
                ))
        }
        for hop in sorted {
            guard let geo = hop.geo else { continue }
            let location = [geo.city, geo.country].filter { !$0.isEmpty }.joined(
                separator: ", ")
            nodes.append(
                VisualRouteNode(
                    id: "hop-\(hop.id)",
                    latitude: geo.latitude,
                    longitude: geo.longitude,
                    title: "\(hop.id). \(location.isEmpty ? (hop.hop.address ?? "*") : location)",
                    subtitle: [geo.flagEmoji, geo.isp].filter { !$0.isEmpty }.joined(
                        separator: " "),
                    kind: .hop,
                    band: VisualRouteLatency.band(for: hop.hop.averageMilliseconds),
                    isCurrent: hop.id == currentTTL,
                    ttl: hop.id
                ))
        }
        if let destination, !sorted.contains(where: { $0.geo?.ip == destination.ip }) {
            nodes.append(
                VisualRouteNode(
                    id: "destination",
                    latitude: destination.latitude,
                    longitude: destination.longitude,
                    title: routeHost,
                    subtitle: destination.locationLine,
                    kind: .destination,
                    band: .unknown,
                    isCurrent: false,
                    ttl: nil
                ))
        }
        self.nodes = nodes
        self.links = VisualTraceroutePath.links(origin: origin, hops: sorted)
        self.lastLocatedHop = sorted.last(where: { $0.geo != nil })
    }

    var mappedHopCount: Int {
        nodes.filter { $0.kind == .hop }.count
    }

    var hasEstimatedLinks: Bool {
        links.contains(where: \.isEstimated)
    }
}

/// What the map camera should do after a view update. Updates to the hop list
/// must leave the user's zoom alone; only a new trace, an explicit Fit Route
/// request or a hop selection moves the camera.
enum VisualRouteMapCameraEvent: Equatable, Sendable {
    case fitRoute
    case selectHop
    case keep
}

struct VisualRouteMapCameraState: Equatable, Sendable {
    private var lastFocusToken: Date?
    private var lastFitRequest = 0
    private var lastSelection: Int?

    mutating func event(
        focusToken: Date?, fitRequest: Int, selectedTTL: Int?
    ) -> VisualRouteMapCameraEvent {
        let focusChanged = focusToken != lastFocusToken
        let fitChanged = fitRequest != lastFitRequest
        let selectionChanged = selectedTTL != lastSelection && selectedTTL != nil
        lastFocusToken = focusToken
        lastFitRequest = fitRequest
        lastSelection = selectedTTL
        if fitChanged || focusChanged { return .fitRoute }
        if selectionChanged { return .selectHop }
        return .keep
    }
}
