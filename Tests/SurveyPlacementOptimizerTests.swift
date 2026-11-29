import XCTest

/// G13: the optimiser places APs against the drawn walls, respects cutouts and
/// the AP budget, and the bill of materials groups identical configurations.
final class SurveyPlacementOptimizerTests: XCTestCase {
    private func request(
        walls: [SurveyWall] = [], cutouts: [SurveyCutout] = [], target: Int = -65,
        limit: Int = 8
    ) -> SurveyPlacementRequest {
        SurveyPlacementRequest(
            widthMeters: 20, heightMeters: 12, walls: walls, cutouts: cutouts,
            targetRSSI: target, maximumAccessPoints: limit, candidateColumns: 5,
            candidateRows: 3, evaluationSteps: 10)
    }

    func testOpenRoomNeedsOneAccessPoint() {
        let result = SurveyPlacementOptimizer.optimise(request())
        XCTAssertEqual(result.accessPoints.count, 1)
        XCTAssertTrue(result.isTargetMet)
        XCTAssertGreaterThanOrEqual(result.coveragePercent, 90)
        XCTAssertNotNil(result.worstRSSI)
        XCTAssertEqual(result.notes.count, 2)
    }

    func testHeavyWallForcesAPsOnBothSides() {
        let wall = SurveyWall(
            id: UUID(), x1: 0.5, y1: 0, x2: 0.5, y2: 1, attenuationDb: 60)
        let result = SurveyPlacementOptimizer.optimise(request(walls: [wall]))
        XCTAssertGreaterThanOrEqual(result.accessPoints.count, 2)
        let left = result.accessPoints.map(\.x).min() ?? 1
        let right = result.accessPoints.map(\.x).max() ?? 0
        XCTAssertLessThan(left, 0.5)
        XCTAssertGreaterThan(right, 0.5)
    }

    func testWallIsNotMountedThrough() {
        let wall = SurveyWall(id: UUID(), x1: 0.5, y1: 0, x2: 0.5, y2: 1, attenuationDb: 60)
        let result = SurveyPlacementOptimizer.optimise(request(walls: [wall]))
        XCTAssertFalse(
            result.accessPoints.contains { abs($0.x - 0.5) < 0.01 },
            "An AP must not sit on the wall it is supposed to be stopped by")
    }

    func testCutoutIsNeitherMeasuredNorPlaced() {
        let cutout = SurveyCutout.new(points: [
            SurveyPoint(x: 0, y: 0), SurveyPoint(x: 0.5, y: 0),
            SurveyPoint(x: 0.5, y: 1), SurveyPoint(x: 0, y: 1),
        ])
        let result = SurveyPlacementOptimizer.optimise(request(cutouts: [cutout]))
        XCTAssertFalse(result.accessPoints.isEmpty)
        XCTAssertTrue(
            result.accessPoints.allSatisfy { !cutout.contains(x: $0.x, y: $0.y) },
            "An AP must not sit inside a cutout")
        XCTAssertTrue(result.isTargetMet, "The remaining half is still easy to cover")
    }

    func testImpossibleTargetPlacesNothing() {
        // No spot brings a single cell to -20 dBm, so adding APs would only
        // spend the budget: the optimiser says so instead.
        let result = SurveyPlacementOptimizer.optimise(request(target: -20, limit: 3))
        XCTAssertTrue(result.accessPoints.isEmpty)
        XCTAssertFalse(result.isTargetMet)
        XCTAssertEqual(result.coveragePercent, 0)
        XCTAssertTrue(
            result.notes.contains { $0.contains("improves coverage") },
            "The note should explain why nothing was placed")
    }

    func testAPBudgetIsRespectedWhenTheFloorDoesNotPass() {
        var request = request(target: -55, limit: 1)
        request.widthMeters = 80
        request.heightMeters = 50
        let result = SurveyPlacementOptimizer.optimise(request)
        XCTAssertEqual(result.accessPoints.count, 1)
        XCTAssertFalse(result.isTargetMet)
        XCTAssertTrue(result.coveragePercent < 90)
    }

    func testPlacedAPsCarryTheRequestedRadio() throws {
        let result = SurveyPlacementOptimizer.optimise(request())
        let ap = try XCTUnwrap(result.accessPoints.first)
        XCTAssertEqual(ap.band, "5GHz")
        XCTAssertEqual(ap.channel, 36)
        XCTAssertEqual(ap.txPowerDbm, 20)
        XCTAssertEqual(ap.antennaPattern, .omni)
    }
}

final class BillOfMaterialsTests: XCTestCase {
    func testLinesGroupIdenticalConfigurationsAndSortByBand() {
        let accessPoints = [
            SurveyAccessPoint.new(x: 0.1, y: 0.1, band: "5GHz", channel: 36),
            SurveyAccessPoint.new(x: 0.3, y: 0.3, band: "5GHz", channel: 36),
            SurveyAccessPoint.new(x: 0.6, y: 0.6, band: "2.4GHz", channel: 6),
        ]
        let lines = SurveyBillOfMaterials.lines(for: accessPoints)
        XCTAssertEqual(lines.count, 2)
        XCTAssertEqual(lines.first?.band, "2.4GHz")
        XCTAssertEqual(lines.map(\.quantity), [1, 2])
        XCTAssertEqual(SurveyBillOfMaterials.total(lines), 3)
    }

    func testSameChannelDifferentPowerIsASeparateLine() {
        let lines = SurveyBillOfMaterials.lines(for: [
            SurveyAccessPoint.new(x: 0.1, y: 0.1, txPowerDbm: 20),
            SurveyAccessPoint.new(x: 0.2, y: 0.2, txPowerDbm: 14),
        ])
        XCTAssertEqual(lines.map(\.quantity), [1, 1])
        XCTAssertEqual(lines.map(\.txPowerDbm), [14, 20])
    }

    func testNoAccessPointsMeansNoLines() {
        XCTAssertTrue(SurveyBillOfMaterials.lines(for: []).isEmpty)
        XCTAssertEqual(SurveyBillOfMaterials.total([]), 0)
    }
}

/// G3b: only SSH-capable hosts become offers, and a WLAN Pi suggests its own
/// account without the user having to remember it.
final class SensorDiscoveryTests: XCTestCase {
    private func device(
        ip: String, hostname: String? = nil, ports: [UInt16] = [], services: [String] = [],
        isThisMac: Bool = false
    ) -> LANDevice {
        LANDevice(
            ip: ip, mac: nil, vendor: nil, hostname: hostname, openPorts: ports,
            latencyMilliseconds: 1, isGateway: false, isThisMac: isThisMac, isNew: false,
            services: services)
    }

    private func scan(_ devices: [LANDevice]) -> LANScanResult {
        LANScanResult(
            interfaceName: "en0", subnet: "192.168.1.0/24", gateway: "192.168.1.1",
            devices: devices, scannedAt: Date(timeIntervalSince1970: 0))
    }

    func testOnlySSHHostsAreOffered() {
        let found = SensorDiscoveryService.sensors(
            in: scan([
                device(ip: "192.168.1.30", ports: [80]),
                device(ip: "192.168.1.40", ports: [22], isThisMac: true),
                device(ip: "192.168.1.20", hostname: "wlanpi-1", ports: [22]),
            ]))
        XCTAssertEqual(found.map(\.host), ["192.168.1.20"])
        XCTAssertEqual(found.first?.name, "wlanpi-1")
        XCTAssertEqual(found.first?.port, 22)
    }

    func testBonjourServiceCountsWithoutAnOpenPort() {
        let found = SensorDiscoveryService.sensors(
            in: scan([
                device(ip: "192.168.1.50", hostname: "sensor-b", services: ["SSH"])
            ]))
        XCTAssertEqual(found.count, 1)
        XCTAssertNil(found.first?.suggestedUser, "Only a WLAN Pi suggests an account")
    }

    func testWLANPiSuggestsItsAccount() {
        let found = SensorDiscoveryService.sensors(
            in: scan([device(ip: "192.168.1.60", hostname: "WLANPi", ports: [22])]))
        XCTAssertEqual(found.first?.suggestedUser, "wlanpi")
    }

    func testResultsAreOrderedByAddress() {
        let found = SensorDiscoveryService.sensors(
            in: scan([
                device(ip: "192.168.1.100", ports: [22]),
                device(ip: "192.168.1.9", ports: [22]),
            ]))
        XCTAssertEqual(found.map(\.host), ["192.168.1.9", "192.168.1.100"])
    }
}
