import Foundation
import LanFiCore

enum MultiSensorCaptureError: LocalizedError, Equatable {
    case timedOut(TimeInterval)

    var errorDescription: String? {
        switch self {
        case .timedOut(let seconds):
            return String(
                format: String(localized: "The capture did not finish within %lld s and was stopped."),
                Int(seconds.rounded()))
        }
    }
}

struct MultiSensorCaptureResult: Equatable {
    struct Failure: Equatable, Sendable {
        let sensor: String
        let message: String
    }

    /// Nil when no sensor delivered frames, so the caller never points at a
    /// file that only contains interface blocks.
    let mergedURL: URL?
    let packetCount: Int
    let sensorNames: [String]
    let failures: [Failure]
}

/// What one sensor produced: its capture, or why it produced none.
private enum SensorOutcome: Sendable {
    case source(CaptureSource)
    case failure(MultiSensorCaptureResult.Failure)
}

/// G3: captures the same channel-window from several saved sensors at once and
/// merges the results into one pcapng.
///
/// Every sensor gets its own ssh session in its own task, so the walk of a
/// building covers all its radios in the time of one capture instead of the sum
/// of them. Each capture runs under an overall deadline; a sensor that is slow,
/// unreachable or past its deadline is recorded and skipped, so it cannot hold
/// the others. The merge always takes the sensors in the order they were
/// configured, whatever order they finished in, so interface ids and packet
/// order stay deterministic.
enum MultiSensorCaptureService {
    struct Settings {
        var interfaceName = "en0"
        var duration = 20
        var monitorMode = true
        var filter = ""

        static let `default` = Settings()
    }

    /// One sensor's capture, resolved into `localURL`. Injected so the parallel
    /// orchestration can be tested without ssh.
    typealias SensorCapture = @Sendable (RemoteCaptureRequest, URL) async throws -> Void

    /// Time on top of the capture duration for the ssh handshake, the transfer
    /// and the remote cleanup.
    static let handshakeAllowance: TimeInterval = 120

    static func defaultTimeout(for settings: Settings) -> TimeInterval {
        TimeInterval(max(5, settings.duration)) + handshakeAllowance
    }

    static func request(for sensor: RemoteSensor, settings: Settings) -> RemoteCaptureRequest {
        RemoteCaptureRequest(
            sensor: sensor, interfaceName: settings.interfaceName, duration: settings.duration,
            monitorMode: settings.monitorMode, filter: settings.filter)
    }

    static func capture(
        sensors: [RemoteSensor], settings: Settings, mergedURL: URL,
        timeout: TimeInterval? = nil,
        progress: (@MainActor (Int, String) -> Void)? = nil,
        sensorCapture: @escaping SensorCapture = { request, url in
            try await RemoteCaptureService.capture(request, localURL: url)
        }
    ) async throws -> MultiSensorCaptureResult {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("lanfi-merge-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let deadline = timeout ?? defaultTimeout(for: settings)
        var outcomes: [Int: SensorOutcome] = [:]

        await withTaskGroup(of: (Int, SensorOutcome).self) { group in
            for (index, sensor) in sensors.enumerated() {
                let url = directory.appendingPathComponent(
                    "\(safeFileName(sensor.name))-\(index).pcap")
                let request = request(for: sensor, settings: settings)
                group.addTask {
                    await progress?(index, sensor.name)
                    do {
                        try await withTimeout(deadline) {
                            try await sensorCapture(request, url)
                        }
                        return (index, readOutcome(sensor: sensor, url: url))
                    } catch {
                        return (
                            index,
                            SensorOutcome.failure(
                                .init(sensor: sensor.name, message: error.localizedDescription))
                        )
                    }
                }
            }
            for await (index, outcome) in group { outcomes[index] = outcome }
        }

        // Configured sensor order, not completion order: the merge writes the
        // interface blocks in this order and a test can rely on it.
        var sources: [CaptureSource] = []
        var failures: [MultiSensorCaptureResult.Failure] = []
        for index in sensors.indices {
            switch outcomes[index] {
            case .source(let source): sources.append(source)
            case .failure(let failure): failures.append(failure)
            case nil:
                failures.append(
                    .init(
                        sensor: sensors[index].name,
                        message: String(localized: "The sensor returned nothing.")))
            }
        }

        guard !sources.isEmpty else {
            return MultiSensorCaptureResult(
                mergedURL: nil, packetCount: 0, sensorNames: [], failures: failures)
        }

        let merged = try PcapMerge.merge(sources)
        try Data(merged.pcapng).write(to: mergedURL, options: .atomic)
        return MultiSensorCaptureResult(
            mergedURL: mergedURL, packetCount: merged.packetCount,
            sensorNames: merged.sensorNames, failures: failures)
    }

    /// Runs one sensor's capture under an overall deadline. The remote call has
    /// its own ssh and scp limits; this is the backstop that keeps one stuck
    /// sensor from holding the group, and cancelling it cancels the child
    /// process through `SupervisedCommand`.
    static func withTimeout<T: Sendable>(
        _ seconds: TimeInterval, _ work: @escaping @Sendable () async throws -> T
    ) async throws -> T {
        try await withThrowingTaskGroup(of: T.self) { group in
            group.addTask { try await work() }
            group.addTask {
                try await Task.sleep(nanoseconds: UInt64(max(0, seconds) * 1_000_000_000))
                throw MultiSensorCaptureError.timedOut(seconds)
            }
            defer { group.cancelAll() }
            guard let value = try await group.next() else { throw CancellationError() }
            return value
        }
    }

    private static func readOutcome(sensor: RemoteSensor, url: URL) -> SensorOutcome {
        do {
            let data = try Data(contentsOf: url)
            let capture = try PcapFile.parse([UInt8](data))
            guard capture.linkType == 105 || capture.linkType == 127 else {
                return .failure(
                    .init(
                        sensor: sensor.name,
                        message: String(
                            format: String(
                                localized:
                                    "Captured link type %lld, not 802.11. Turn monitor mode on, or pick the monitor interface."
                            ), capture.linkType)))
            }
            return .source(
                CaptureSource(
                    name: sensor.name, detail: "\(sensor.username)@\(sensor.host)",
                    capture: capture))
        } catch {
            return .failure(.init(sensor: sensor.name, message: error.localizedDescription))
        }
    }

    /// Sensor names are user-supplied, so they cannot be pasted into a path.
    static func safeFileName(_ name: String) -> String {
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let cleaned = String(
            name.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" })
        let trimmed = cleaned.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        return trimmed.isEmpty ? "sensor" : String(trimmed.prefix(40))
    }
}
