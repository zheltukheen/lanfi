import AppKit
import MapKit
import SwiftUI
import LanFiCore

struct VisualTracerouteToolView: View {
    @ObservedObject var model: VisualTracerouteToolModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
            controls
            if let error = model.errorMessage {
                ToolkitErrorBanner(message: error)
            }
            HStack(alignment: .top, spacing: DesignToken.Spacing.medium) {
                map
                hopList
            }
            .frame(minHeight: 240, maxHeight: .infinity)
            if !model.hops.isEmpty {
                hopTable
            }
        }
        .appContentPadding()
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: model.hops.count)
    }

    // MARK: - Controls

    private var controls: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.compact) {
                    ToolTargetField(
                        text: $model.host, placeholder: "Host or IP address",
                        isRunning: model.isRunning, onSubmit: { model.run() })
                    Stepper("Max hops: \(model.maxHops)", value: $model.maxHops, in: 1...40)
                        .font(.caption)
                    if model.isRunning {
                        AppButton("Stop", tone: .secondary) { model.stop() }
                    } else {
                        AppButton("Trace", tone: .primary) { model.run() }
                    }
                    AppButton("Clear", tone: .quiet) { model.clear() }
                        .disabled(model.hops.isEmpty)
                    Spacer()
                    StatusPill(text: statusText, tone: statusTone)
                }
                // The classic Traceroute screen's controls live here now, so the
                // merged view can probe as often and as long as it used to.
                HStack(spacing: DesignToken.Spacing.large) {
                    Stepper("Probes: \(model.probes)", value: $model.probes, in: 1...3)
                        .font(.caption)
                        .fixedSize()
                    Stepper("Timeout: \(model.waitSeconds) s", value: $model.waitSeconds, in: 1...10)
                        .font(.caption)
                        .fixedSize()
                    Toggle("Resolve names", isOn: $model.resolveNames)
                        .font(.caption)
                    Spacer()
                }
                Text("A single trace: one pass over the route.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
    }

    // MARK: - Hop table

    /// The sortable hop table from the classic Traceroute screen: the map shows
    /// where the route goes, this shows exactly what each probe returned.
    private var hopTable: some View {
        ToolkitCard(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("Hops")
                    Spacer()
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(model.routeHost)
                            .font(.caption2.monospaced())
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                        if let startedAt = model.startedAt {
                            Text(startedAt.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .padding(.horizontal, DesignToken.Spacing.card)
                .padding(.top, DesignToken.Spacing.medium)
                .padding(.bottom, DesignToken.Spacing.tight)

                AppTable(
                    columns: hopColumns, rows: model.hops, initialKey: "ttl",
                    selection: Binding(
                        get: { model.selectedTTL },
                        set: { model.selectHop($0) })
                )
                .frame(height: ToolkitTableHeight.rows(model.hops.count, minimum: 120, maximum: 260))
            }
        }
    }

    private var hopColumns: [AppTableColumn<VisualTracerouteHop>] {
        [
            AppTableColumn(
                id: "ttl", title: "Hop", minWidth: 40,
                value: { .number($0.id) },
                cell: { hop in
                    AnyView(
                        Text("\(hop.id)")
                            .font(.caption.monospacedDigit())
                            .foregroundColor(.secondary))
                }),
            AppTableColumn(
                id: "address", title: "Address", minWidth: 130,
                value: { .text($0.hop.address) },
                cell: { hop in
                    AnyView(
                        Text(hop.hop.address ?? "*")
                            .font(.caption.monospaced())
                            .lineLimit(1))
                }),
            AppTableColumn(
                id: "name", title: "Name", minWidth: 120,
                value: { .text($0.hop.hostname) },
                cell: { hop in
                    AnyView(
                        Text(hop.hop.hostname ?? "—")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .lineLimit(1))
                }),
            AppTableColumn(
                id: "latency", title: "Latency", minWidth: 70,
                value: { .number($0.hop.averageMilliseconds) },
                cell: { hop in
                    AnyView(
                        Text(
                            hop.hop.averageMilliseconds.map { String(format: "%.1f ms", $0) } ?? "—"
                        )
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.secondary))
                }),
            AppTableColumn(
                id: "location", title: "Location", minWidth: 160,
                value: { .text(locationTitle($0)) },
                cell: { hop in
                    AnyView(
                        Text(locationTitle(hop))
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .lineLimit(1))
                }),
        ]
    }

    private var statusText: String {
        switch model.phase {
        case .idle:
            return model.hops.isEmpty
                ? String(localized: "Ready")
                : String(format: String(localized: "%lld hops"), model.hops.count)
        case .tracing:
            return String(localized: "Tracing…")
        case .retrying:
            return String(localized: "Retrying…")
        case .enriching:
            return String(localized: "Resolving locations…")
        }
    }

    private var statusTone: StatusTone {
        switch model.phase {
        case .idle: return model.hops.isEmpty ? .neutral : .good
        case .tracing, .retrying, .enriching: return .running
        }
    }

    // MARK: - Map

    private var map: some View {
        ZStack(alignment: .topLeading) {
            RouteMapView(
                nodes: mapNodes, links: snapshot.links, focusToken: model.startedAt,
                fitRequest: model.fitRequest, selectedTTL: model.selectedTTL,
                onSelect: { model.selectHop($0) })
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                progressCard
                Spacer(minLength: 0)
                legend
                Text("Locations are approximate.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, DesignToken.Spacing.compact)
                    .padding(.vertical, DesignToken.Spacing.tight)
                    .background(.regularMaterial, in: Capsule())
            }
            .padding(DesignToken.Spacing.medium)
            if model.hops.isEmpty && !model.isRunning {
                emptyHint
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .overlay(alignment: .topTrailing) {
            if !snapshot.nodes.isEmpty {
                AppButton(
                    "Fit Route", systemImage: "arrow.up.left.and.arrow.down.right",
                    tone: .secondary
                ) {
                    model.fitRoute()
                }
                .help("Fit Route")
                .padding(DesignToken.Spacing.medium)
            }
        }
        .appCardSurface(fill: .clear)
    }

    private var progressCard: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.micro) {
            HStack(spacing: DesignToken.Spacing.micro) {
                if model.isRunning {
                    ProgressView()
                        .controlSize(.small)
                }
                Text(headline)
                    .font(Theme.Typography.captionEmphasis)
                    .lineLimit(1)
                Spacer(minLength: 6)
                Text(model.probe.rawValue.uppercased())
                    .font(.caption2.monospaced())
                    .foregroundColor(.secondary)
            }
            Text(detail)
                .font(.caption2.monospaced())
                .foregroundColor(.secondary)
                .lineLimit(1)
                .truncationMode(.middle)
            if model.phase == .enriching, let last = model.lastLocatedText {
                Text(String(format: String(localized: "Last located: %@"), last))
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            ProgressView(value: model.progress)
                .progressViewStyle(.linear)
        }
        .padding(DesignToken.Spacing.compact)
        .frame(maxWidth: 320, alignment: .leading)
        .appCardSurface()
    }

    private var headline: String {
        switch model.phase {
        case .idle:
            if model.hops.isEmpty { return String(localized: "Ready to trace") }
            return String(
                format: String(localized: "Trace finished · %lld hops"), model.hops.count)
        case .tracing:
            return String(format: String(localized: "Tracing %@"), model.routeHost)
        case .retrying:
            return String(localized: "Retrying with UDP probes")
        case .enriching:
            return String(localized: "Resolving locations…")
        }
    }

    private var detail: String {
        if model.isRunning {
            if let address = model.currentAddress {
                let latency = model.currentMilliseconds.map { String(format: " · %.1f ms", $0) } ?? ""
                return "\(address)\(latency)"
            }
            if model.phase == .enriching, let last = model.lastLocatedText {
                return last
            }
            return String(localized: "Waiting for replies…")
        }
        guard !model.hops.isEmpty else {
            return String(localized: "Public hops are pinned as they respond")
        }
        return String(
            format: String(localized: "%lld of %lld hops mapped"), model.mappedCount,
            model.hops.count)
    }

    private var legend: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
            HStack(spacing: DesignToken.Spacing.compact) {
                legendItem(color: NSColor(AppPalette.ok), text: "< 40 ms")
                legendItem(color: NSColor(AppPalette.warning), text: "< 120 ms")
                legendItem(color: NSColor(AppPalette.danger), text: "≥ 120 ms")
            }
            if snapshot.hasEstimatedLinks {
                HStack(spacing: DesignToken.Spacing.tight) {
                    Capsule()
                        .stroke(.secondary, style: StrokeStyle(lineWidth: 2, dash: [4, 3]))
                        .frame(
                            width: DesignToken.Layout.legendSwatchWidth,
                            height: DesignToken.Layout.legendSwatchHeight)
                    Text("Estimated path (unmapped hops)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
        .padding(.horizontal, DesignToken.Spacing.compact)
        .padding(.vertical, DesignToken.Spacing.tight)
        .background(.regularMaterial, in: Capsule())
    }

    private func legendItem(color: NSColor, text: String) -> some View {
        HStack(spacing: DesignToken.Spacing.tight) {
            Circle()
                .fill(Color(nsColor: color))
                .frame(width: DesignToken.Layout.statusDot, height: DesignToken.Layout.statusDot)
            Text(text)
                .font(.caption2.monospaced())
                .foregroundColor(.secondary)
        }
    }

    private var emptyHint: some View {
        VStack(spacing: DesignToken.Spacing.micro) {
            Image(systemName: "map")
                .font(Theme.Typography.leadingGlyphLarge)
                .foregroundColor(.secondary)
            Text("Trace a route on the map")
                .font(.callout.weight(.medium))
            Text("The map follows the trace hop by hop.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .appContentPadding()
        .appCardSurface(radius: Theme.Radius.sheet)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var snapshot: VisualRouteMapSnapshot {
        VisualRouteMapSnapshot(
            origin: model.origin, destination: model.destination, hops: model.hops,
            currentTTL: model.currentTTL, routeHost: model.routeHost)
    }

    private var mapNodes: [RouteMapNode] {
        snapshot.nodes.map { node in
            RouteMapNode(
                id: node.id,
                coordinate: CLLocationCoordinate2D(
                    latitude: node.latitude, longitude: node.longitude),
                title: node.title,
                subtitle: node.subtitle,
                kind: RouteMapKind(node.kind),
                band: node.band,
                isCurrent: node.isCurrent,
                ttl: node.ttl
            )
        }
    }

    // MARK: - Hop list

    private var hopList: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Route")
                        .font(.caption2.weight(.semibold))
                        .foregroundColor(.secondary)
                        .textCase(.uppercase)
                    Spacer()
                    Text(model.routeHost)
                        .font(.caption2.monospaced())
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                .padding(.bottom, DesignToken.Spacing.tight)

                ForEach(model.hops) { hop in
                    hopRow(hop)
                        .contentShape(Rectangle())
                        .onTapGesture { model.selectHop(hop.id) }
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }

                if model.isRunning {
                    waitingRow
                }

                Text("GeoIP lookups use ipwho.is; only public hop addresses are sent.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .padding(.top, DesignToken.Spacing.small)
            }
            .padding(DesignToken.Spacing.compact)
        }
        .frame(width: 350)
        .appCardSurface()
    }

    private var waitingRow: some View {
        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
            ProgressView()
                .controlSize(.small)
                .frame(width: 20)
            Text(waitingText)
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .padding(.vertical, DesignToken.Spacing.tight)
    }

    private var waitingText: String {
        switch model.phase {
        case .retrying:
            return String(localized: "Retrying with UDP probes…")
        case .enriching:
            return String(localized: "Resolving locations…")
        case .idle, .tracing:
            return String(localized: "Waiting for hop \(model.hops.count + 1)…")
        }
    }

    private func hopRow(_ hop: VisualTracerouteHop) -> some View {
        let isCurrent = hop.id == model.currentTTL
        let isSelected = hop.id == model.selectedTTL
        return HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
            Text("\(hop.id)")
                .font(.caption.monospacedDigit())
                .foregroundColor(.secondary)
                .frame(width: 20, alignment: .trailing)
            Text(hop.geo?.flag ?? "•")
                .frame(width: 22)
            VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                Text(locationTitle(hop))
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                Text(hop.hop.address ?? "*")
                    .font(.caption2.monospaced())
                    .foregroundColor(.secondary)
                if let hostname = hop.hop.hostname, !hostname.isEmpty {
                    Text(hostname)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            if let ms = hop.hop.averageMilliseconds {
                Text(String(format: "%.1f ms", ms))
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(.secondary)
            }
        }
        .padding(.vertical, DesignToken.Spacing.tight)
        .padding(.horizontal, DesignToken.Spacing.tight)
        .background(
            RoundedRectangle(cornerRadius: DesignToken.Radius.control)
                .fill(
                    isSelected
                        ? Color.accentColor.opacity(0.2)
                        : (isCurrent ? Color.accentColor.opacity(0.12) : Color.clear))
        )
        .accessibilityElement(children: .combine)
    }

    private func locationTitle(_ hop: VisualTracerouteHop) -> String {
        guard let geo = hop.geo else {
            if hop.hop.timedOut { return String(localized: "No response") }
            if let address = hop.hop.address,
                VisualTracerouteFilter.isPublic(address)
            {
                return String(localized: "Location unavailable")
            }
            return String(localized: "Private / local hop")
        }
        return [geo.city, geo.country].filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

// MARK: - Map nodes

private enum RouteMapKind {
    case origin
    case hop
    case destination

    init(_ kind: VisualRouteNodeKind) {
        switch kind {
        case .origin: self = .origin
        case .hop: self = .hop
        case .destination: self = .destination
        }
    }
}

private struct RouteMapNode: Identifiable {
    let id: String
    let coordinate: CLLocationCoordinate2D
    let title: String
    let subtitle: String
    let kind: RouteMapKind
    let band: VisualRouteLatency
    let isCurrent: Bool
    let ttl: Int?

    var tint: NSColor {
        if isCurrent { return .controlAccentColor }
        switch kind {
        case .origin: return NSColor(AppPalette.ok)
        case .destination: return .systemPink
        case .hop:
            switch band {
            case .fast: return NSColor(AppPalette.ok)
            case .moderate: return NSColor(AppPalette.warning)
            case .slow: return NSColor(AppPalette.danger)
            case .unknown: return .systemGray
            }
        }
    }

    var glyphText: String? {
        if kind == .hop { return String(id.dropFirst(5)) }
        return nil
    }

    init(
        id: String, coordinate: CLLocationCoordinate2D, title: String, subtitle: String,
        kind: RouteMapKind, band: VisualRouteLatency, isCurrent: Bool, ttl: Int?
    ) {
        self.id = id
        self.coordinate = coordinate
        self.title = title
        self.subtitle = subtitle
        self.kind = kind
        self.band = band
        self.isCurrent = isCurrent
        self.ttl = ttl
    }

    var glyphSymbol: String? {
        switch kind {
        case .origin: return "desktopcomputer"
        case .destination: return "flag.checkered"
        case .hop: return nil
        }
    }
}

private final class RouteAnnotation: NSObject, MKAnnotation {
    var node: RouteMapNode
    dynamic var coordinate: CLLocationCoordinate2D

    init(node: RouteMapNode) {
        self.node = node
        self.coordinate = node.coordinate
        super.init()
    }

    var title: String? { node.title }
    var subtitle: String? { node.subtitle }
}

private final class RouteAnnotationView: MKMarkerAnnotationView {
    static let reuseIdentifier = "RouteHop"

    override init(annotation: MKAnnotation?, reuseIdentifier: String?) {
        super.init(annotation: annotation, reuseIdentifier: reuseIdentifier)
        canShowCallout = true
        animatesWhenAdded = true
        displayPriority = .required
    }

    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func apply(_ node: RouteMapNode) {
        markerTintColor = node.tint
        if let symbol = node.glyphSymbol {
            glyphImage = NSImage(systemSymbolName: symbol, accessibilityDescription: node.title)
            glyphText = nil
        } else {
            glyphImage = nil
            glyphText = node.glyphText
        }
        displayPriority = node.isCurrent ? .required : .defaultHigh
        zPriority = node.isCurrent ? .max : .defaultSelected
    }
}

private struct RouteMapView: NSViewRepresentable {
    let nodes: [RouteMapNode]
    let links: [VisualRouteLink]
    let focusToken: Date?
    let fitRequest: Int
    let selectedTTL: Int?
    let onSelect: (Int?) -> Void

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.isZoomEnabled = true
        map.isScrollEnabled = true
        map.showsCompass = true
        map.pointOfInterestFilter = .excludingAll
        return map
    }

    func updateNSView(_ map: MKMapView, context: Context) {
        let coordinator = context.coordinator
        coordinator.onSelect = onSelect
        updateAnnotations(on: map)
        updateOverlays(on: map, coordinator: coordinator)
        syncSelection(on: map)
        applyCamera(on: map, coordinator: coordinator)
    }

    /// Mirrors the model selection onto the map without moving the camera. The
    /// map and the hop list share one selection value.
    private func syncSelection(on map: MKMapView) {
        let current = map.selectedAnnotations.compactMap { $0 as? RouteAnnotation }
        if let selectedTTL {
            if !current.contains(where: { $0.node.ttl == selectedTTL }),
                let annotation = map.annotations.compactMap({ $0 as? RouteAnnotation })
                    .first(where: { $0.node.ttl == selectedTTL })
            {
                map.selectAnnotation(annotation, animated: true)
            }
        } else if !current.isEmpty {
            for annotation in current {
                map.deselectAnnotation(annotation, animated: false)
            }
        }
    }

    private func updateAnnotations(on map: MKMapView) {
        let existing = map.annotations.compactMap { $0 as? RouteAnnotation }
        var byID = Dictionary(uniqueKeysWithValues: existing.map { ($0.node.id, $0) })

        for node in nodes {
            if let annotation = byID.removeValue(forKey: node.id) {
                annotation.node = node
                if annotation.coordinate.latitude != node.coordinate.latitude
                    || annotation.coordinate.longitude != node.coordinate.longitude
                {
                    annotation.coordinate = node.coordinate
                }
                if let view = map.view(for: annotation) as? RouteAnnotationView {
                    view.apply(node)
                }
            } else {
                map.addAnnotation(RouteAnnotation(node: node))
            }
        }
        if !byID.isEmpty {
            map.removeAnnotations(Array(byID.values))
        }
    }

    private func updateOverlays(on map: MKMapView, coordinator: Coordinator) {
        map.removeOverlays(map.overlays)
        coordinator.lineColors.removeAll()
        coordinator.estimatedLines.removeAll()
        for link in links {
            var coordinates = [
                CLLocationCoordinate2D(
                    latitude: link.fromLatitude, longitude: link.fromLongitude),
                CLLocationCoordinate2D(latitude: link.toLatitude, longitude: link.toLongitude),
            ]
            let line = MKPolyline(coordinates: &coordinates, count: coordinates.count)
            coordinator.lineColors[ObjectIdentifier(line)] = Coordinator.color(
                for: VisualRouteLatency.band(for: link.milliseconds))
            if link.isEstimated {
                coordinator.estimatedLines.insert(ObjectIdentifier(line))
            }
            map.addOverlay(line)
        }
    }

    /// The camera moves only on a new trace, an explicit Fit Route or a new hop
    /// selection. A hop update on its own keeps the zoom the user chose.
    private func applyCamera(on map: MKMapView, coordinator: Coordinator) {
        let event = coordinator.camera.event(
            focusToken: focusToken, fitRequest: fitRequest, selectedTTL: selectedTTL)
        switch event {
        case .fitRoute:
            fitRoute(on: map)
        case .selectHop:
            guard let selectedTTL,
                let annotation = map.annotations.compactMap({ $0 as? RouteAnnotation })
                    .first(where: { $0.node.ttl == selectedTTL })
            else { return }
            map.setRegion(
                MKCoordinateRegion(
                    center: annotation.coordinate,
                    latitudinalMeters: 300_000,
                    longitudinalMeters: 300_000),
                animated: true)
        case .keep:
            break
        }
    }

    private func fitRoute(on map: MKMapView) {
        let annotations = map.annotations.compactMap { $0 as? RouteAnnotation }
        guard let first = annotations.first else { return }
        var rect = MKMapRect.null
        for annotation in annotations {
            let point = MKMapPoint(annotation.coordinate)
            rect = rect.union(MKMapRect(x: point.x, y: point.y, width: 0, height: 0))
        }
        if rect.size.width < 1 || rect.size.height < 1 {
            map.setRegion(
                MKCoordinateRegion(
                    center: first.coordinate,
                    latitudinalMeters: 900_000,
                    longitudinalMeters: 900_000),
                animated: true
            )
            return
        }
        map.setVisibleMapRect(
            rect,
            edgePadding: NSEdgeInsets(top: 70, left: 90, bottom: 70, right: 90),
            animated: true
        )
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var lineColors: [ObjectIdentifier: NSColor] = [:]
        var estimatedLines: Set<ObjectIdentifier> = []
        var camera = VisualRouteMapCameraState()
        var onSelect: ((Int?) -> Void)?

        static func color(for band: VisualRouteLatency) -> NSColor {
            switch band {
            case .fast: return NSColor(AppPalette.ok)
            case .moderate: return NSColor(AppPalette.warning)
            case .slow: return NSColor(AppPalette.danger)
            case .unknown: return .controlAccentColor
            }
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            guard let route = annotation as? RouteAnnotation else { return nil }
            let view =
                (mapView.dequeueReusableAnnotationView(
                    withIdentifier: RouteAnnotationView.reuseIdentifier)
                    as? RouteAnnotationView)
                ?? RouteAnnotationView(
                    annotation: annotation, reuseIdentifier: RouteAnnotationView.reuseIdentifier)
            view.annotation = annotation
            view.apply(route.node)
            return view
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            guard let line = overlay as? MKPolyline else {
                return MKOverlayRenderer(overlay: overlay)
            }
            let renderer = MKPolylineRenderer(polyline: line)
            let id = ObjectIdentifier(line)
            let estimated = estimatedLines.contains(id)
            renderer.strokeColor = (lineColors[id] ?? .controlAccentColor).withAlphaComponent(
                estimated ? 0.65 : 1)
            renderer.lineWidth = 4
            renderer.lineCap = .round
            renderer.lineJoin = .round
            if estimated {
                renderer.lineDashPattern = [7, 5]
            }
            return renderer
        }

        func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
            guard let route = view.annotation as? RouteAnnotation, let ttl = route.node.ttl
            else { return }
            onSelect?(ttl)
        }

        func mapView(_ mapView: MKMapView, didDeselect view: MKAnnotationView) {
            guard let route = view.annotation as? RouteAnnotation, route.node.ttl != nil else {
                return
            }
            if mapView.selectedAnnotations.isEmpty {
                onSelect?(nil)
            }
        }
    }
}
