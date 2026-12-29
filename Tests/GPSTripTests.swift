import Foundation
import MapKit
import XCTest
import LanFiCore

final class GPSTripTests: XCTestCase {
    private let point = GeoPoint(latitude: 51.5075, longitude: -0.1278)

    @MainActor
    func testMapKitAnnotationsOnDetachedMap() throws {
        let map = MKMapView(frame: .zero)
        let bridge = GPSMapAnnotations()
        let start = GeoPoint(latitude: 1, longitude: 1)
        let east = GeoPoint(latitude: 1, longitude: 1.001)
        var trip = GPSTrip(name: "Demo")
        trip.record(bssid: "A", ssid: "Lab", rssi: -70, isOpen: false, band: "5GHz", channel: 36, at: start)
        trip.record(bssid: "B", ssid: "Guest", rssi: -80, isOpen: true, band: "5GHz", channel: 36, at: start)
        bridge.apply(
            GPSMapChanges(previous: nil, current: trip, requestedFit: false), trip: trip, current: start, to: map)
        let unchanged = try XCTUnwrap(bridge.pins["B"])
        XCTAssertEqual(map.annotations.count, 3)
        XCTAssertTrue(map.overlays.isEmpty)
        let previous = trip
        trip.record(bssid: "A", ssid: "Lab", rssi: -45, isOpen: true, band: "5GHz", channel: 36, at: east)
        bridge.apply(
            GPSMapChanges(previous: previous, current: trip, requestedFit: false), trip: trip, current: east, to: map)
        let pins = map.annotations.compactMap { $0 as? GPSPinAnnotation }
        XCTAssertEqual(pins.count, 2)
        XCTAssertTrue(pins.contains { $0 === unchanged })
        let moved = try XCTUnwrap(pins.first { $0.pin.id == "A" })
        XCTAssertEqual(moved.coordinate.longitude, east.longitude)
        XCTAssertEqual(moved.pin.rssi, -45)
        XCTAssertTrue(moved.pin.isOpen)
        XCTAssertEqual(map.annotations.compactMap { $0 as? CurrentPositionAnnotation }.map(\.point), [east])
        XCTAssertEqual((map.overlays.first as? MKPolyline)?.pointCount, 2)
        bridge.apply(GPSMapChanges(previous: trip, current: nil, requestedFit: false), trip: nil, current: nil, to: map)
        XCTAssertTrue(map.annotations.isEmpty)
        XCTAssertTrue(map.overlays.isEmpty)
    }

    func testMapUpdatesOnlyChangedPinsAndPreservesViewport() {
        var trip = GPSTrip(name: "Demo")
        trip.record(bssid: "A", ssid: "Office", rssi: -80, isOpen: false, band: "5GHz", channel: 36, at: point)
        XCTAssertTrue(GPSMapChanges(previous: nil, current: trip, requestedFit: false).fit)
        let old = trip
        let east = GeoPoint(latitude: point.latitude, longitude: point.longitude + 0.001)
        trip.record(bssid: "A", ssid: "Office", rssi: -60, isOpen: true, band: "5GHz", channel: 36, at: east)
        let changes = GPSMapChanges(previous: old, current: trip, requestedFit: false)
        XCTAssertEqual(changes.removed, ["A"])
        XCTAssertEqual(changes.updated.first?.rssi, -60)
        XCTAssertTrue(changes.trackChanged)
        XCTAssertFalse(changes.fit)
        XCTAssertTrue(GPSMapChanges(previous: trip, current: trip, requestedFit: true).fit)
        XCTAssertFalse(GPSMapChanges(previous: trip, current: nil, requestedFit: true).fit)
        let empty = GPSTrip(name: "Empty")
        let cleared = GPSMapChanges(previous: trip, current: empty, requestedFit: false)
        XCTAssertEqual(cleared.removed, ["A"])
        XCTAssertFalse(cleared.fit)
        var other = GPSTrip(name: "Other")
        other.record(bssid: "B", ssid: "Lab", rssi: -55, isOpen: false, band: "5GHz", channel: 36, at: point)
        other.record(bssid: "C", ssid: "Guest", rssi: -70, isOpen: true, band: "2.4GHz", channel: 1, at: east)
        let switched = GPSMapChanges(previous: trip, current: other, requestedFit: false)
        XCTAssertTrue(switched.fit)
        XCTAssertEqual(Set(switched.updated.map(\.id)), ["B", "C"])
    }

    func testStrongestObservationWinsPerBSSID() {
        var trip = GPSTrip(name: "Office")
        trip.record(
            bssid: "AA:BB:CC:DD:EE:01", ssid: "Office", rssi: -70, isOpen: false,
            band: "5GHz", channel: 36, at: point)
        let second = GeoPoint(latitude: 51.5076, longitude: -0.1279)
        trip.record(
            bssid: "aa:bb:cc:dd:ee:01", ssid: "Office", rssi: -55, isOpen: false,
            band: "5GHz", channel: 36, at: second)
        trip.record(
            bssid: "AA:BB:CC:DD:EE:01", ssid: "Office", rssi: -80, isOpen: false,
            band: "5GHz", channel: 36, at: point)

        XCTAssertEqual(trip.pins.count, 1)
        XCTAssertEqual(trip.pins.first?.rssi, -55)
        XCTAssertEqual(trip.pins.first?.latitude ?? 0, second.latitude, accuracy: 0.000001)
        XCTAssertEqual(trip.track.count, 3)
    }

    func testOpenAndSecuredCounts() {
        var trip = GPSTrip(name: "Cafe")
        trip.record(
            bssid: "1", ssid: "Guest", rssi: -60, isOpen: true, band: "2.4GHz",
            channel: 6, at: point)
        trip.record(
            bssid: "2", ssid: "Home", rssi: -50, isOpen: false, band: "5GHz",
            channel: 44, at: point)
        XCTAssertEqual(trip.openCount, 1)
        XCTAssertEqual(trip.securedCount, 1)
    }

    func testGeoJSONHasPointPerNetworkAndTrackLine() throws {
        var trip = GPSTrip(name: "Walk")
        trip.record(
            bssid: "AA:BB", ssid: "One", rssi: -61, isOpen: true, band: "2.4GHz",
            channel: 1, at: point)
        trip.record(
            bssid: "AA:BB", ssid: "One", rssi: -62, isOpen: true, band: "2.4GHz",
            channel: 1, at: GeoPoint(latitude: 51.5077, longitude: -0.1280))
        let text = GPSTripExport.geoJSON(trip)
        let data = try XCTUnwrap(text.data(using: .utf8))
        let object = try XCTUnwrap(
            JSONSerialization.jsonObject(with: data) as? [String: Any])
        let features = try XCTUnwrap(object["features"] as? [[String: Any]])
        XCTAssertEqual(features.count, 2)
        let pointFeature = try XCTUnwrap(features.first)
        let geometry = try XCTUnwrap(pointFeature["geometry"] as? [String: Any])
        XCTAssertEqual(geometry["type"] as? String, "Point")
        let properties = try XCTUnwrap(pointFeature["properties"] as? [String: Any])
        XCTAssertEqual(properties["bssid"] as? String, "AA:BB")
        XCTAssertEqual(properties["security"] as? String, "open")
    }

    func testCSVEscapesAndCarriesEveryPin() {
        var trip = GPSTrip(name: "Walk")
        trip.record(
            bssid: "AA:BB", ssid: "Cafe, Guest", rssi: -61, isOpen: true,
            band: "2.4GHz", channel: 1, at: point)
        let lines = GPSTripExport.csv(trip).split(separator: "\n")
        XCTAssertEqual(lines.first, "ssid,bssid,latitude,longitude,rssi_dbm,security,band,channel,seen_at")
        XCTAssertEqual(lines.count, 2)
        XCTAssertTrue(lines[1].contains("\"Cafe, Guest\""))
        XCTAssertTrue(lines[1].contains("open"))
    }

    func testStoreRoundTripsNamedTrips() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let store = GPSTripStore(url: directory.appendingPathComponent("gps-trips.json"))
        var trip = GPSTrip(name: "Home")
        trip.record(
            bssid: "AA:BB", ssid: "Home", rssi: -50, isOpen: false, band: "5GHz",
            channel: 36, at: point)
        try store.save([trip])
        let loaded = store.load()
        XCTAssertEqual(loaded.count, 1)
        XCTAssertEqual(loaded.first?.name, "Home")
        XCTAssertEqual(loaded.first?.pins.first?.bssid, "AA:BB")
        try? FileManager.default.removeItem(at: directory)
    }
}

@MainActor
final class GPSTripRecorderTests: XCTestCase {
    @MainActor
    func testFailedStopKeepsTripForRetry() throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try Data().write(to: folder)
        defer { try? FileManager.default.removeItem(at: folder) }
        let store = GPSTripStore(url: folder.appendingPathComponent("trips.json"))
        let recorder = GPSTripRecorder(store: store)
        recorder.start(name: "Walk")
        recorder.stop()
        XCTAssertTrue(recorder.saveFailed)
        XCTAssertNotNil(recorder.trips.first?.endedAt)
        try FileManager.default.removeItem(at: folder)
        XCTAssertTrue(recorder.save())
        XCTAssertFalse(recorder.saveFailed)
        XCTAssertEqual(store.load().first?.id, recorder.trips.first?.id)
    }
    @MainActor
    func testTrackSurvivesWithoutNewNetworks() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = GPSTripStore(url: directory.appendingPathComponent("trips.json"))
        let recorder = GPSTripRecorder(store: store, sampleInterval: 3600)
        var point = GeoPoint(latitude: 1, longitude: 1)
        recorder.location = { point }
        recorder.start(name: "Fixture")
        point = GeoPoint(latitude: 1, longitude: 1.001)
        recorder.sampleNow()
        recorder.stop()
        XCTAssertEqual(store.load().first?.track.count, 2)
        XCTAssertEqual(store.load().first?.pins.count, 0)
    }

    func testRecordsOnlyWhileStartedAndStopsOnStop() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent(UUID().uuidString, isDirectory: true)
        let store = GPSTripStore(url: directory.appendingPathComponent("gps-trips.json"))
        let recorder = GPSTripRecorder(store: store, sampleInterval: 3600)
        let point = GeoPoint(latitude: 51.5, longitude: -0.12)
        recorder.location = { point }
        recorder.networks = {
            [
                makeNetwork(
                    bssid: "AA:BB:CC:DD:EE:01", ssid: "Office", band: .band5,
                    channel: 36, security: "WPA2", signal: -58)
            ]
        }
        XCTAssertTrue(recorder.trips.isEmpty)

        recorder.start(name: "Test walk")
        XCTAssertTrue(recorder.isRecording)
        XCTAssertEqual(recorder.trips.first?.pins.count, 1)
        recorder.stop()
        XCTAssertFalse(recorder.isRecording)
        XCTAssertNotNil(recorder.trips.first?.endedAt)

        recorder.sampleNow()
        XCTAssertEqual(recorder.trips.first?.pins.count, 1, "stopped recorder adds nothing")
        try? FileManager.default.removeItem(at: directory)
    }

    func testPinsAccessibilityPointsSortStrongestFirst() {
        let pins = [
            GPSNetworkPin(
                bssid: "B1", ssid: "Weak", latitude: 51.5, longitude: 0.0, rssi: -80, isOpen: false, band: "2.4GHz",
                channel: 6, seenAt: Date()),
            GPSNetworkPin(
                bssid: "B2", ssid: "Strong", latitude: 51.6, longitude: 0.1, rssi: -50, isOpen: true, band: "5GHz",
                channel: 36, seenAt: Date()),
        ]
        XCTAssertEqual(pins.accessibilityPoints().map(\.ssid), ["Strong", "Weak"])
    }
}
