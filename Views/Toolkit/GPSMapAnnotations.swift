import MapKit
import LanFiCore

@MainActor
final class GPSMapAnnotations {
    private(set) var pins: [String: GPSPinAnnotation] = [:]
    private(set) var line: MKPolyline?
    private(set) var position: CurrentPositionAnnotation?

    func apply(_ changes: GPSMapChanges, trip: GPSTrip?, current: GeoPoint?, to map: MKMapView) {
        for id in changes.removed {
            if let annotation = pins.removeValue(forKey: id) { map.removeAnnotation(annotation) }
        }
        for pin in changes.updated {
            let annotation = GPSPinAnnotation(pin: pin)
            pins[pin.id] = annotation
            map.addAnnotation(annotation)
        }
        if changes.trackChanged {
            if let line = line { map.removeOverlay(line) }
            line = nil
            if let track = trip?.track, track.count > 1 {
                let coordinates = track.map { CLLocationCoordinate2D(latitude: $0.latitude, longitude: $0.longitude) }
                let line = MKPolyline(coordinates: coordinates, count: coordinates.count)
                self.line = line
                map.addOverlay(line)
            }
        }
        if position?.point != current {
            if let position = position { map.removeAnnotation(position) }
            position = current.map(CurrentPositionAnnotation.init)
            if let position = position { map.addAnnotation(position) }
        }
    }
}

final class GPSPinAnnotation: NSObject, MKAnnotation {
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

final class CurrentPositionAnnotation: NSObject, MKAnnotation {
    let point: GeoPoint
    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: point.latitude, longitude: point.longitude)
    }
    var title: String? { String(localized: "You") }

    init(point: GeoPoint) {
        self.point = point
    }
}
