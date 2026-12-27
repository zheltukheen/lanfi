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
    @StateObject private var recorder = GPSTripRecorder()
    @StateObject private var location = CurrentLocationProvider()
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
            recorder.networks = { [weak analyzerRef] in analyzerRef?.allNetworks ?? [] }
            recorder.location = { [weak locationRef] in locationRef?.coordinate }
            // Do not ask for Location on appear: the user starts a trip or
            // presses Locate, so the system prompt has a visible reason.
        }
        .onChange(of: location.coordinate) { point in
            if point != nil, recorder.isRecording, recorder.displayedTrip?.pins.isEmpty ?? true {
                recorder.sampleNow()
            }
        }
    }

    /// The same header strip every toolkit screen uses: controls on the left,
    /// export on the right, one height and one inset.
    private var headerBar: some View {
        ToolkitHeaderBar(title: "GPS map") {
            HStack(spacing: DesignToken.Spacing.small) {
                TextField("Trip name", text: $tripName)
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 200)
                if recorder.isRecording {
                    AppButton("Stop", systemImage: "stop.circle.fill", tone: .primary) {
                        recorder.stop()
                    }
                } else {
                    AppButton("Start trip", systemImage: "record.circle", tone: .primary) {
                        location.request()
                        recorder.start(name: tripName)
                        tripName = ""
                    }
                }
                AppButton("Locate", systemImage: "location", isEnabled: !location.isRequesting) {
                    location.request()
                }
            }
        } trailing: {
            Menu {
                Button("GeoJSON…") { export(.geoJSON) }
                Button("CSV…") { export(.csv) }
            } label: {
                Label("Export", systemImage: "square.and.arrow.up")
            }
            .appMenuStyle()
            .disabled(recorder.displayedTrip == nil)
        }
    }

    private var map: some View {
        GPSNetworkMap(trip: recorder.displayedTrip, current: location.coordinate, fitRequest: fitRequest)
            .overlay(alignment: .topLeading) {
                if let trip = recorder.displayedTrip, !trip.pins.isEmpty || !trip.track.isEmpty {
                    Button("Fit Trip") { fitRequest += 1 }.padding()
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
                Text(location.statusDescription)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Text(recorder.statusMessage)
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
    }

    private var pinsTable: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            SectionLabel("Pinned networks")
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
                StatusPill(
                    text: $0.isOpen ? "Open network" : "Secured",
                    tone: $0.isOpen ? .good : .bad)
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
        panel.canCreateDirectories = true
        panel.nameFieldStringValue =
            "\(trip.name.replacingOccurrences(of: "/", with: "-")).\(kind == .geoJSON ? "geojson" : "csv")"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let text = kind == .geoJSON ? GPSTripExport.geoJSON(trip) : GPSTripExport.csv(trip)
        do {
            try text.write(to: url, atomically: true, encoding: .utf8)
            message = String(localized: "Exported \(trip.pins.count) networks.")
        } catch {
            exportError = String(format: String(localized: "Export failed: %@"), error.localizedDescription)
        }
    }
}

// MARK: - Map

private struct GPSNetworkMap: NSViewRepresentable {
    let trip: GPSTrip?
    let current: GeoPoint?
    let fitRequest: Int

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.showsCompass = true
        map.showsScale = true
        map.pointOfInterestFilter = .excludingAll
        return map
    }

    func updateNSView(_ map: MKMapView, context: Context) {
        let coordinator = context.coordinator
        let needsFit =
            coordinator.fitRequest != fitRequest || coordinator.trip?.id != trip?.id
            || (coordinator.trip?.pins.isEmpty != false && coordinator.trip?.track.isEmpty != false)
        guard coordinator.trip != trip || coordinator.current != current || coordinator.fitRequest != fitRequest else {
            return
        }
        coordinator.trip = trip
        coordinator.current = current
        coordinator.fitRequest = fitRequest

        map.removeAnnotations(map.annotations)
        map.removeOverlays(map.overlays)
        guard let trip else { return }

        for pin in trip.pins {
            map.addAnnotation(GPSPinAnnotation(pin: pin))
        }
        if trip.track.count > 1 {
            var coordinates = trip.track.map {
                CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
            }
            map.addOverlay(MKPolyline(coordinates: &coordinates, count: coordinates.count))
        }
        if let current {
            map.addAnnotation(
                CurrentPositionAnnotation(
                    coordinate: CLLocationCoordinate2D(
                        latitude: current.latitude, longitude: current.longitude)))
        }
        let points =
            trip.pins.map {
                CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
            }
            + trip.track.map {
                CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude)
            }
        guard needsFit, !points.isEmpty else { return }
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

    final class Coordinator: NSObject, MKMapViewDelegate {
        var trip: GPSTrip?
        var current: GeoPoint?
        var fitRequest = 0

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

private final class GPSPinAnnotation: NSObject, MKAnnotation {
    let pin: GPSNetworkPin
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: pin.latitude, longitude: pin.longitude)
    }
    var title: String? { pin.ssid.isEmpty ? pin.bssid : pin.ssid }
    var subtitle: String? {
        "\(pin.rssi) dBm · \(pin.isOpen ? "open" : "secured") · \(pin.band) ch \(pin.channel)"
    }

    init(pin: GPSNetworkPin) {
        self.pin = pin
    }
}

private final class CurrentPositionAnnotation: NSObject, MKAnnotation {
    let coordinate: CLLocationCoordinate2D
    var title: String? { String(localized: "You") }

    init(coordinate: CLLocationCoordinate2D) {
        self.coordinate = coordinate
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
