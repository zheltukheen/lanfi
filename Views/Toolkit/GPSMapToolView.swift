import Accessibility
import AppKit
import MapKit
import SwiftUI
import LanFiCore

/// P1.9: pin the networks seen during an opt-in GPS walk on a real map.
/// Open networks are green, secured ones red; the strongest observation per
/// BSSID wins, and each walk is saved as a named trip that can be reopened or
/// exported as GeoJSON/CSV. macOS location is Wi-Fi-derived and approximate.
struct GPSMapToolView: View {
    @ObservedObject var analyzer: AnalyzerViewModel
    @ObservedObject var recorder: GPSTripRecorder
    @ObservedObject var location: CurrentLocationProvider
    @State private var following = false
    #if DEBUG
        @State private var demoPosition = GeoPoint(latitude: 1, longitude: 1)
    #endif
    @State private var locateRequest = 0
    @State private var fitRequest = 0
    @State private var tripName = ""
    @State private var message: String?
    @State private var exportError: String?

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            ScrollView {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                    map
                    summary
                    pinsTable
                    tripsCard
                    Text(
                        "Location is used only while a trip is recording, stays on this Mac, and is never attached to the live scan or sent anywhere. macOS derives it from Wi-Fi, so expect street-level accuracy, not survey-grade."
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                }
                .appContentPadding()
            }
        }
        .onAppear {
            // The recorder keeps these closures past the view's lifetime, so
            // they capture the objects weakly instead of holding them alive.
            let analyzerRef: AnalyzerViewModel? = analyzer
            let locationRef: CurrentLocationProvider? = location
            recorder.networks = { [weak analyzerRef] in
                guard let analyzerRef, analyzerRef.loadedSession == nil else { return [] }
                return analyzerRef.allNetworks
            }
            recorder.location = { [weak locationRef] in locationRef?.recentCoordinate }
            #if DEBUG
                if DemoData.isEnabled {
                    recorder.location = { nil }
                    if let last = recorder.activeTrip?.track.last { demoPosition = last }
                }
            #endif
            // Do not ask for Location on appear: the user starts a trip or
            // presses Locate, so the system prompt has a visible reason.
        }
        .onChange(of: location.coordinate) { point in
            if point != nil, !recorder.isRecording { locateRequest += 1 }
            if point != nil, recorder.isRecording, recorder.activeTrip?.pins.isEmpty ?? true {
                recorder.sampleNow()
            }
        }
    }

    /// The same header strip every toolkit screen uses: controls on the left,
    /// export on the right, one height and one inset.
    private var headerBar: some View {
        ToolkitHeaderBar(title: "GPS map") {
            HStack(spacing: DesignToken.Spacing.small) {
                Group {
                    if let active = recorder.activeTrip {
                        Text(active.name).lineLimit(1)
                    } else {
                        TextField("Trip name", text: $tripName).textFieldStyle(.roundedBorder)
                    }
                }.frame(width: 200)
                if recorder.isRecording {
                    AppButton("Stop", systemImage: "stop.circle.fill", tone: .primary) {
                        following = false
                        location.stopTracking()
                        recorder.stop()
                    }
                } else {
                    AppButton("Start trip", systemImage: "record.circle", tone: .primary) {
                        #if DEBUG
                            if DemoData.isEnabled {
                                demoPosition = GeoPoint(latitude: 1, longitude: 1)
                                let point = demoPosition
                                recorder.location = { point }
                                recorder.start(name: tripName.isEmpty ? "Demo" : tripName)
                                recorder.location = { nil }
                                tripName = ""
                                return
                            }
                        #endif
                        location.startTracking()
                        recorder.start(name: tripName)
                        tripName = ""
                    }
                }
                if recorder.isRecording {
                    Toggle("Follow position", isOn: $following).toggleStyle(.switch)
                }
                AppButton("Locate", systemImage: "location", isEnabled: !location.isRequesting) {
                    #if DEBUG
                        if DemoData.isEnabled {
                            locateRequest += 1
                            return
                        }
                    #endif
                    if recorder.isRecording { locateRequest += 1 } else { location.request() }
                }
            }
        } trailing: {
            Menu {
                Button("GeoJSON…") { export(.geoJSON) }
                Button("CSV…") { export(.csv) }
            } label: {
                Label("Export", systemImage: "square.and.arrow.up")
                    .help(recorder.displayedTrip?.name ?? "")
            }
            .appMenuStyle()
            .help("Export")
            .disabled(recorder.displayedTrip == nil)
        }
    }

    @ViewBuilder private var map: some View {
        #if DEBUG
            if DemoData.isEnabled {
                VStack {
                    DemoTripMap(
                        trip: recorder.displayedTrip, position: demoPosition,
                        following: $following, fit: fitRequest, locate: locateRequest
                    )
                    .frame(height: 340)
                    HStack {
                        Text(verbatim: "Demo · " + String(recorder.displayedTrip?.track.count ?? 0))
                        Spacer()
                        if recorder.isRecording {
                            Button("Forward") {
                                let point = GeoPoint(
                                    latitude: demoPosition.latitude,
                                    longitude: demoPosition.longitude + 0.0004)
                                demoPosition = point
                                recorder.location = { point }
                                recorder.sampleNow()
                                recorder.location = { nil }
                            }
                        }
                        Button("Fit Trip") {
                            following = false; fitRequest += 1
                        }
                        .disabled(recorder.displayedTrip?.track.isEmpty != false)
                    }
                }
            } else {
                liveMap
            }
        #else
            liveMap
        #endif
    }

    private var liveMap: some View {
        GPSNetworkMap(
            trip: recorder.displayedTrip, current: location.coordinate, fitRequest: fitRequest,
            locateRequest: locateRequest, following: $following
        )
        .overlay(alignment: .topLeading) {
            if let trip = recorder.displayedTrip, !trip.pins.isEmpty || !trip.track.isEmpty {
                Button("Fit Trip") {
                    following = false; fitRequest += 1
                }.padding()
            } else {
                Text("No points").padding().background(.regularMaterial)
            }
        }
        .frame(height: 340)
        .clipShape(RoundedRectangle(cornerRadius: DesignToken.Radius.card))
        .overlay(
            RoundedRectangle(cornerRadius: DesignToken.Radius.card)
                .strokeBorder(Theme.Surface.cardStroke, lineWidth: Theme.Stroke.hairline)
        )
        .accessibilityElement(children: .ignore)
        .accessibilityChartDescriptor(
            GPSMapDescriptor(pins: recorder.displayedTrip?.pins ?? [])
        )
        .accessibilityLabel("GPS network map")
        .accessibilityValue(
            Text(
                String(
                    format: String(localized: "%lld pinned networks, %lld open"),
                    recorder.displayedTrip?.pins.count ?? 0,
                    recorder.displayedTrip?.openCount ?? 0)))
    }

    private var summary: some View {
        HStack(spacing: DesignToken.Spacing.large) {
            StatTile(
                value: "\(recorder.displayedTrip?.pins.count ?? 0)", label: "Networks")
            StatTile(
                value: "\(recorder.displayedTrip?.openCount ?? 0)", label: "Open network")
            StatTile(
                value: "\(recorder.displayedTrip?.securedCount ?? 0)", label: "Secured")
            StatTile(
                value: String(format: "%.0f m", GeoMath.spanMeters(recorder.displayedTrip?.track ?? [])),
                label: "Distance walked")
            Spacer()
            VStack(alignment: .trailing, spacing: DesignToken.Spacing.hairline) {
                Text(positionSource)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                if recorder.saveFailed {
                    HStack {
                        Text("Could not save the trip").foregroundColor(AppPalette.danger)
                        AppButton("Retry") { recorder.save() }
                    }
                } else {
                    Text(recorder.statusMessage)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private var positionSource: String {
        #if DEBUG
            if DemoData.isEnabled { return "Demo" }
        #endif
        return location.statusDescription
    }

    private var pinsTable: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            HStack {
                SectionLabel("Pinned networks")
                if let trip = recorder.displayedTrip {
                    Text(trip.name).font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                Label("Open network", systemImage: "lock.open").foregroundColor(AppPalette.ok)
                Label("Secured", systemImage: "lock").foregroundColor(AppPalette.danger)
            }.font(.caption)
            let pins = recorder.displayedTrip?.pins ?? []
            if pins.isEmpty {
                Text("Start a trip and walk the area; each network is pinned at its strongest position.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .padding(DesignToken.Spacing.medium)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .appCardSurface()
            } else {
                AppTable(
                    columns: columns, rows: pins, initialKey: "rssi", ascending: false
                )
                .frame(height: min(420, CGFloat(pins.count) * 34 + 44))
                .appCardSurface()
            }
        }
    }

    private var columns: [AppTableColumn<GPSNetworkPin>] {
        [
            AppTableColumn(id: "ssid", title: "SSID", minWidth: 140) {
                .text($0.ssid)
            } cell: {
                Text($0.ssid.isEmpty ? "—" : $0.ssid).lineLimit(1)
            },
            AppTableColumn(id: "bssid", title: "BSSID", minWidth: 140) {
                .text($0.bssid)
            } cell: {
                Text($0.bssid).font(.caption.monospaced()).foregroundColor(.secondary)
            },
            AppTableColumn(id: "rssi", title: "Signal", minWidth: 70) {
                .number(Double($0.rssi))
            } cell: {
                Text("\($0.rssi) dBm").font(.caption.monospacedDigit())
            },
            AppTableColumn(id: "security", title: "Security", minWidth: 80, isSortable: false) {
                .text($0.isOpen ? "open" : "secured")
            } cell: {
                Label(
                    $0.isOpen ? String(localized: "Open network") : String(localized: "Secured"),
                    systemImage: $0.isOpen ? "lock.open" : "lock.fill"
                )
                .font(.caption)
                .lineLimit(1)
            },
            AppTableColumn(id: "band", title: "Band", minWidth: 70) {
                .text($0.band)
            } cell: {
                Text($0.band).font(.caption)
            },
            AppTableColumn(id: "channel", title: "Channel", minWidth: 70) {
                .number(Double($0.channel))
            } cell: {
                Text("\($0.channel)").font(.caption.monospacedDigit())
            },
        ]
    }

    private var tripsCard: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            HStack {
                SectionLabel("Saved trips")
                Spacer()
                if let trip = recorder.displayedTrip {
                    Button(role: .destructive) {
                        if recorder.activeTripID == trip.id { location.stopTracking() }
                        recorder.delete(trip.id)
                    } label: {
                        Label("Delete", systemImage: "trash")
                    }
                    .buttonStyle(.borderless)
                }
            }
            if recorder.trips.isEmpty {
                Text("No trips saved yet.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } else {
                ForEach(recorder.trips.sorted { $0.startedAt > $1.startedAt }) { trip in
                    Button {
                        recorder.select(trip.id)
                    } label: {
                        HStack(spacing: DesignToken.Spacing.small) {
                            Image(
                                systemName: trip.id == recorder.displayedTrip?.id
                                    ? "largecircle.fill.circle" : "circle"
                            )
                            .foregroundColor(.accentColor)
                            VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                                Text(trip.name).font(Theme.Typography.bodyText)
                                Text(
                                    "\(trip.pins.count) networks · \(String(format: "%.0f m", GeoMath.spanMeters(trip.track))) · \(trip.startedAt.formatted(date: .abbreviated, time: .shortened))"
                                )
                                .font(.caption2)
                                .foregroundColor(.secondary)
                            }
                            Spacer()
                            if trip.isRecording {
                                StatusPill(text: "Recording", tone: .warning)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.vertical, DesignToken.Spacing.tight)
                    .accessibilityLabel(
                        "\(trip.name), \(trip.pins.count) networks")
                }
            }
            if let message {
                Text(message).font(.caption2).foregroundColor(.secondary)
            }
            if let error = exportError {
                Text(error).font(.caption2).foregroundColor(AppPalette.danger)
            }
        }
        .padding(DesignToken.Spacing.medium)
        .appCardSurface()
    }

    private enum ExportKind { case geoJSON, csv }

    private func export(_ kind: ExportKind) {
        guard let trip = recorder.displayedTrip else { return }
        let panel = NSSavePanel()
        #if DEBUG
            if DemoData.isEnabled { panel.directoryURL = FileManager.default.temporaryDirectory }
        #endif
        panel.message = String(localized: "GPS network map") + " · " + trip.name + " · " + String(localized: "Location")
        panel.canCreateDirectories = true
        panel.nameFieldStringValue =
            "\(trip.name.replacingOccurrences(of: "/", with: "-")).\(kind == .geoJSON ? "geojson" : "csv")"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let text = kind == .geoJSON ? GPSTripExport.geoJSON(trip) : GPSTripExport.csv(trip)
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            exportError = nil
            message = String(localized: "Exported \(trip.pins.count) networks.")
        } catch {
            message = nil
            exportError = String(format: String(localized: "Export failed: %@"), error.localizedDescription)
        }
    }
}

// MARK: - Map

private struct GPSNetworkMap: NSViewRepresentable {
    let trip: GPSTrip?
    let current: GeoPoint?
    let fitRequest: Int
    let locateRequest: Int
    @Binding var following: Bool

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> MKMapView {
        let map = InteractiveMap()
        map.onManualMove = { following = false }
        map.delegate = context.coordinator
        map.showsCompass = true
        map.showsScale = true
        map.pointOfInterestFilter = .excludingAll
        return map
    }

    func updateNSView(_ map: MKMapView, context: Context) {
        let coordinator = context.coordinator
        let locate = coordinator.locateRequest != locateRequest
        let follow = following && (coordinator.current != current || !coordinator.following)
        coordinator.following = following
        guard
            coordinator.trip != trip || coordinator.current != current || coordinator.fitRequest != fitRequest || locate
                || follow
        else {
            return
        }
        let changes = GPSMapChanges(
            previous: coordinator.trip, current: trip,
            requestedFit: coordinator.fitRequest != fitRequest)
        coordinator.trip = trip
        coordinator.current = current
        coordinator.fitRequest = fitRequest
        coordinator.locateRequest = locateRequest

        coordinator.annotations.apply(changes, trip: trip, current: current, to: map)
        if (locate || follow), let position = coordinator.annotations.position {
            map.setCenter(position.coordinate, animated: false)
            return
        }
        guard let trip else { return }
        let points =
            trip.pins.map {
                CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
            }
            + trip.track.map {
                CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
            }
        guard changes.fit, !points.isEmpty else { return }
        map.setVisibleMapRect(
            mapRect(for: points),
            edgePadding: NSEdgeInsets(
                top: 40, left: 40, bottom: 40, right: 40), animated: false)
    }

    private func mapRect(for points: [CLLocationCoordinate2D]) -> MKMapRect {
        var rect = MKMapRect.null
        for point in points {
            let mapPoint = MKMapPoint(point)
            rect = rect.union(MKMapRect(x: mapPoint.x, y: mapPoint.y, width: 0, height: 0))
        }
        let dx = max(500, rect.size.width * 0.15)
        let dy = max(500, rect.size.height * 0.15)
        return rect.insetBy(dx: -dx, dy: -dy)
    }

    final class InteractiveMap: MKMapView {
        var onManualMove: (() -> Void)?

        override func mouseDragged(with event: NSEvent) {
            onManualMove?()
            super.mouseDragged(with: event)
        }

        override func scrollWheel(with event: NSEvent) {
            onManualMove?()
            super.scrollWheel(with: event)
        }

        override func magnify(with event: NSEvent) {
            onManualMove?()
            super.magnify(with: event)
        }
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var trip: GPSTrip?
        var current: GeoPoint?
        var fitRequest = 0
        var locateRequest = 0
        var following = false
        let annotations = GPSMapAnnotations()

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if annotation is CurrentPositionAnnotation {
                let identifier = "current"
                let view =
                    mapView.dequeueReusableAnnotationView(withIdentifier: identifier)
                    as? MKMarkerAnnotationView
                    ?? MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: identifier)
                view.markerTintColor = NSColor(AppPalette.info)
                view.glyphImage = NSImage(systemSymbolName: "location.fill", accessibilityDescription: nil)
                view.annotation = annotation
                return view
            }
            guard let pin = annotation as? GPSPinAnnotation else { return nil }
            let identifier = "network"
            let view =
                mapView.dequeueReusableAnnotationView(withIdentifier: identifier)
                as? MKMarkerAnnotationView
                ?? MKMarkerAnnotationView(annotation: annotation, reuseIdentifier: identifier)
            view.annotation = annotation
            view.markerTintColor = NSColor(pin.pin.isOpen ? AppPalette.ok : AppPalette.danger)
            view.glyphImage = NSImage(
                systemSymbolName: pin.pin.isOpen ? "lock.open" : "lock",
                accessibilityDescription: pin.pin.isOpen ? "Open network" : "Secured network")
            view.titleVisibility = .adaptive
            return view
        }

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            guard let polyline = overlay as? MKPolyline else {
                return MKOverlayRenderer(overlay: overlay)
            }
            let renderer = MKPolylineRenderer(polyline: polyline)
            renderer.strokeColor = .secondaryLabelColor
            renderer.lineWidth = 2
            renderer.lineDashPattern = [4, 4]
            return renderer
        }
    }
}

/// VoiceOver audio graph for the GPS map: one discontinuous series, one
/// point per pin. Latitude runs on the x axis and longitude on the y axis,
/// so the pitch follows the east–west position of each pinned network.
private struct GPSMapDescriptor: AXChartDescriptorRepresentable {
    let pins: [GPSNetworkPin]

    func makeChartDescriptor() -> AXChartDescriptor {
        let points = pins.accessibilityPoints()
        let latitudes = points.map(\.latitude)
        let longitudes = points.map(\.longitude)
        let xAxis = AXNumericDataAxisDescriptor(
            title: "Latitude",
            range: (latitudes.min() ?? 0)...(latitudes.max() ?? 1),
            gridlinePositions: []
        ) { value in String(format: "%.5f°", value) }
        let yAxis = AXNumericDataAxisDescriptor(
            title: "Longitude",
            range: (longitudes.min() ?? 0)...(longitudes.max() ?? 1),
            gridlinePositions: []
        ) { value in String(format: "%.5f°", value) }
        let title = String(localized: "GPS network map")
        return AXChartDescriptor(
            title: title,
            summary: String(
                format: String(localized: "%lld pinned networks, %lld open"),
                points.count, points.filter(\.isOpen).count),
            xAxis: xAxis,
            yAxis: yAxis,
            additionalAxes: [],
            series: [
                AXDataSeriesDescriptor(
                    name: title,
                    isContinuous: false,
                    dataPoints: points.map { pin in
                        AXDataPoint(
                            x: pin.latitude,
                            y: pin.longitude,
                            label: String(
                                format: "%@, %.5f°, %.5f°, %lld dBm, %@",
                                pin.ssid.isEmpty ? pin.bssid : pin.ssid, pin.latitude,
                                pin.longitude, pin.rssi, String(localized: pin.isOpen ? "Open" : "Secured")))
                    })
            ])
    }
}

#if DEBUG
    /// Offline projection for exercising the same recording and export paths without map tiles.
    private struct DemoTripMap: View {
        let trip: GPSTrip?
        let position: GeoPoint
        @Binding var following: Bool
        let fit: Int
        let locate: Int
        @State private var center = GeoPoint(latitude: 1, longitude: 1)
        @State private var scale = 120000.0
        @State private var dragOrigin: GeoPoint?

        var body: some View {
            GeometryReader { geo in
                Canvas { context, size in
                    func project(_ point: GeoPoint) -> CGPoint {
                        CGPoint(
                            x: size.width / 2 + (point.longitude - center.longitude) * scale,
                            y: size.height / 2 - (point.latitude - center.latitude) * scale)
                    }
                    var path = Path()
                    for (index, point) in (trip?.track ?? []).enumerated() {
                        if index == 0 { path.move(to: project(point)) } else { path.addLine(to: project(point)) }
                    }
                    context.stroke(path, with: .color(.secondary), lineWidth: 2)
                    for pin in trip?.pins ?? [] {
                        let pt = project(GeoPoint(latitude: pin.latitude, longitude: pin.longitude))
                        context.fill(
                            Path(ellipseIn: CGRect(x: pt.x - 6, y: pt.y - 6, width: 12, height: 12)),
                            with: .color(pin.isOpen ? AppPalette.ok : AppPalette.danger))
                    }
                    if trip?.isRecording == true {
                        let pt = project(position)
                        context.fill(
                            Path(ellipseIn: CGRect(x: pt.x - 5, y: pt.y - 5, width: 10, height: 10)),
                            with: .color(.accentColor))
                    }
                }
                .background(Theme.Surface.panel)
                .contentShape(Rectangle())
                .gesture(
                    DragGesture().onChanged { event in
                        following = false
                        if dragOrigin == nil { dragOrigin = center }
                        guard let origin = dragOrigin else { return }
                        center = GeoPoint(
                            latitude: origin.latitude + event.translation.height / scale,
                            longitude: origin.longitude - event.translation.width / scale)
                    }.onEnded { _ in dragOrigin = nil }
                )
                .overlay(alignment: .topTrailing) {
                    HStack {
                        Button {
                            following = false; scale /= 1.5
                        } label: {
                            Image(systemName: "minus.magnifyingglass")
                        }
                        Button {
                            following = false; scale *= 1.5
                        } label: {
                            Image(systemName: "plus.magnifyingglass")
                        }
                    }.padding()
                }
                .onAppear { fitTrip(geo.size) }
                .onChange(of: trip?.id) { _ in fitTrip(geo.size) }
                .onChange(of: fit) { _ in fitTrip(geo.size) }
                .onChange(of: locate) { _ in center = position }
                .onChange(of: position) { point in if following { center = point } }
                .onChange(of: following) { enabled in if enabled { center = position } }
                .accessibilityElement(children: .contain)
                .accessibilityValue(
                    Text(verbatim: String(format: "%.5f / %.5f · %.0f", center.latitude, center.longitude, scale)))
            }
        }

        private func fitTrip(_ size: CGSize) {
            guard let points = trip?.track, let first = points.first else { return }
            let west = points.map(\.longitude).min() ?? first.longitude
            let east = points.map(\.longitude).max() ?? first.longitude
            let north = points.map(\.latitude).max() ?? first.latitude
            let south = points.map(\.latitude).min() ?? first.latitude
            center = GeoPoint(latitude: (north + south) / 2, longitude: (west + east) / 2)
            scale = min(
                120000, (size.width - 100) / max(0.0001, east - west),
                (size.height - 100) / max(0.0001, north - south))
        }
    }
#endif
