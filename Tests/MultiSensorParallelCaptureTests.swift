import LanFiCore
import XCTest

/// G3: every sensor captures at the same time, the merge keeps the configured
/// sensor order, and a sensor that fails or overruns its deadline is reported
/// instead of blocking the rest.
final class MultiSensorParallelCaptureTests: XCTestCase {
    private func sensor(_ name: String) -> RemoteSensor {
        RemoteSensor.new(name: name, host: "192.0.2.10", username: "lanfi")
    }

    private func temporaryURL() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("lanfi-parallel-\(UUID().uuidString).pcapng")
    }

    /// One beacon at a fixed time, so the merge order is decided by the sensor
    /// order rather than by the clock of the fake capture.
    private func writeBeacon(to url: URL, index: Int = 0) throws {
        let networks = DemoData.networks()
        let data = PcapExporter.makeCapture(
            networks: [networks[index % networks.count]],
            timestamp: Date(timeIntervalSince1970: 1_700_000_000))
        try data.write(to: url)
    }

    func testSensorsCaptureAtTheSameTimeAndMergeInConfiguredOrder() async throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let sensors = [sensor("alpha"), sensor("beta"), sensor("gamma")]

        let started = Date()
        let result = try await MultiSensorCaptureService.capture(
            sensors: sensors, settings: .default, mergedURL: url, timeout: 10,
            sensorCapture: { request, localURL in
                try await Task.sleep(nanoseconds: 350_000_000)
                try self.writeBeacon(to: localURL, index: request.sensor.name.count)
            })

        let elapsed = Date().timeIntervalSince(started)
        XCTAssertLessThan(
            elapsed, 0.9, "three 0.35 s captures must overlap, took \(elapsed)s")
        XCTAssertEqual(result.sensorNames, ["alpha", "beta", "gamma"])
        XCTAssertEqual(result.packetCount, 3)
        XCTAssertTrue(result.failures.isEmpty)
        XCTAssertTrue(FileManager.default.fileExists(atPath: url.path))
    }

    /// Completion order is reversed on purpose: the merge must still list the
    /// sensors in the order they were configured.
    func testMergeOrderIgnoresCompletionOrder() async throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let sensors = [sensor("first"), sensor("second"), sensor("third")]

        let result = try await MultiSensorCaptureService.capture(
            sensors: sensors, settings: .default, mergedURL: url, timeout: 10,
            sensorCapture: { request, localURL in
                let delay: UInt64 =
                    request.sensor.name == "first" ? 300_000_000 : 50_000_000
                try await Task.sleep(nanoseconds: delay)
                try self.writeBeacon(to: localURL)
            })

        XCTAssertEqual(result.sensorNames, ["first", "second", "third"])
    }

    func testOneFailingSensorDoesNotDiscardTheOthers() async throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let sensors = [sensor("good"), sensor("bad")]

        let result = try await MultiSensorCaptureService.capture(
            sensors: sensors, settings: .default, mergedURL: url, timeout: 10,
            sensorCapture: { request, localURL in
                guard request.sensor.name != "bad" else {
                    throw RemoteSensorError.sshFailed("host is unreachable")
                }
                try self.writeBeacon(to: localURL)
            })

        XCTAssertEqual(result.sensorNames, ["good"])
        XCTAssertEqual(result.failures.map(\.sensor), ["bad"])
        XCTAssertTrue(result.failures.first?.message.contains("unreachable") == true)
        XCTAssertEqual(result.packetCount, 1)
    }

    func testASensorPastItsDeadlineIsStoppedAndReported() async throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let sensors = [sensor("fast"), sensor("slow")]

        let started = Date()
        let result = try await MultiSensorCaptureService.capture(
            sensors: sensors, settings: .default, mergedURL: url, timeout: 0.4
        ) { request, localURL in
            if request.sensor.name == "slow" {
                // Cancelled by the deadline; a real capture is stopped the same
                // way through the supervised ssh child.
                try await Task.sleep(nanoseconds: 5_000_000_000)
            }
            try self.writeBeacon(to: localURL)
        }
        let elapsed = Date().timeIntervalSince(started)

        XCTAssertLessThan(elapsed, 3, "the deadline must end the slow sensor, took \(elapsed)s")
        XCTAssertEqual(result.sensorNames, ["fast"])
        XCTAssertEqual(result.failures.map(\.sensor), ["slow"])
        XCTAssertTrue(
            result.failures.first?.message.contains("did not finish") == true,
            "the failure should name the deadline: \(result.failures.first?.message ?? "—")")
    }

    func testNoSensorSucceedingWritesNoFile() async throws {
        let url = temporaryURL()
        defer { try? FileManager.default.removeItem(at: url) }
        let sensors = [sensor("one"), sensor("two")]

        let result = try await MultiSensorCaptureService.capture(
            sensors: sensors, settings: .default, mergedURL: url, timeout: 10,
            sensorCapture: { _, _ in
                throw RemoteSensorError.sshFailed("no route to host")
            })

        XCTAssertNil(result.mergedURL)
        XCTAssertEqual(result.packetCount, 0)
        XCTAssertEqual(result.failures.count, 2)
        XCTAssertFalse(FileManager.default.fileExists(atPath: url.path))
    }

    func testDefaultTimeoutLeavesRoomForTheTransfer() {
        var settings = MultiSensorCaptureService.Settings.default
        settings.duration = 30
        XCTAssertEqual(
            MultiSensorCaptureService.defaultTimeout(for: settings),
            30 + MultiSensorCaptureService.handshakeAllowance)
    }
}
