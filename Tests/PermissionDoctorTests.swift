import XCTest

final class PermissionDoctorTests: XCTestCase {
    private func check(_ report: PermissionDoctorReport, _ kind: PermissionCheck.Kind)
        -> PermissionCheck?
    {
        report.checks.first { $0.kind == kind }
    }

    func testLocationStatesMapToSeparateVerdicts() {
        let granted = PermissionDoctor.evaluate(
            location: .granted, localNetwork: .available,
            wifi: .available(interfaceName: "en0", isPoweredOn: true, ssidReadable: true))
        XCTAssertEqual(check(granted, .location)?.state, .ok)

        let denied = PermissionDoctor.evaluate(
            location: .denied, localNetwork: .available,
            wifi: .available(interfaceName: "en0", isPoweredOn: true, ssidReadable: false))
        XCTAssertEqual(check(denied, .location)?.state, .needsAttention)

        let undecided = PermissionDoctor.evaluate(
            location: .undecided, localNetwork: .available, wifi: .noInterface)
        XCTAssertEqual(check(undecided, .location)?.state, .unknown)
    }

    func testLocalNetworkProbeResultIsNotAnOnOffSetting() {
        let report = PermissionDoctor.evaluate(
            location: .granted, localNetwork: .available, wifi: .noInterface)
        let local = check(report, .localNetwork)
        XCTAssertEqual(local?.state, .ok)
        XCTAssertTrue(local?.detail.contains("probe result, not the setting") == true)
    }

    func testLocalNetworkPolicyDeniedIsActionableAndQualified() {
        let report = PermissionDoctor.evaluate(
            location: .granted, localNetwork: .policyDenied, wifi: .noInterface)
        let local = check(report, .localNetwork)
        XCTAssertEqual(local?.state, .needsAttention)
        XCTAssertTrue(local?.detail.contains("likely off") == true)
        XCTAssertTrue(local?.detail.contains("Local Network") == true)
    }

    func testLocalNetworkTimeoutIsUnknownAndNotProof() {
        let report = PermissionDoctor.evaluate(
            location: .granted, localNetwork: .inconclusive, wifi: .noInterface)
        let local = check(report, .localNetwork)
        XCTAssertEqual(local?.state, .unknown)
        XCTAssertTrue(local?.detail.contains("does not prove") == true)
    }

    func testWiFiAPIStatesAreSeparateFromPermissions() {
        let available = PermissionDoctor.evaluate(
            location: .granted, localNetwork: .available,
            wifi: .available(interfaceName: "en0", isPoweredOn: true, ssidReadable: true))
        XCTAssertEqual(check(available, .wifiAPI)?.state, .ok)
        XCTAssertTrue(check(available, .wifiAPI)?.detail.contains("en0") == true)

        let missing = PermissionDoctor.evaluate(
            location: .granted, localNetwork: .available, wifi: .noInterface)
        XCTAssertEqual(check(missing, .wifiAPI)?.state, .unavailable)
        XCTAssertTrue(check(missing, .wifiAPI)?.detail.contains("not a permission verdict") == true)

        let error = PermissionDoctor.evaluate(
            location: .granted, localNetwork: .available, wifi: .error("timeout"))
        XCTAssertEqual(check(error, .wifiAPI)?.state, .unknown)
        XCTAssertTrue(check(error, .wifiAPI)?.detail.contains("timeout") == true)
    }

    func testSummaryReflectsTheWorstDeterminedState() {
        let clear = PermissionDoctor.evaluate(
            location: .granted, localNetwork: .available,
            wifi: .available(interfaceName: "en0", isPoweredOn: true, ssidReadable: true))
        XCTAssertEqual(clear.summary, .allClear)

        let attention = PermissionDoctor.evaluate(
            location: .denied, localNetwork: .available,
            wifi: .available(interfaceName: "en0", isPoweredOn: true, ssidReadable: false))
        XCTAssertEqual(attention.summary, .needsAttention)

        let unknown = PermissionDoctor.evaluate(
            location: .undecided, localNetwork: .inconclusive, wifi: .noInterface)
        XCTAssertEqual(unknown.summary, .inconclusive)
    }
}
