import Darwin
import Foundation

struct ThroughputReport: Codable, Equatable {
    let downloadMbps: Double?
    let uploadMbps: Double?
    let latencyMilliseconds: Double?
    let responsiveness: Double?
    let testedAt: Date

    var summary: String {
        let down =
            downloadMbps.map {
                String(format: String(localized: "%.0f Mbps down"), $0)
            } ?? String(localized: "down —")
        let up =
            uploadMbps.map {
                String(format: String(localized: "%.0f Mbps up"), $0)
            } ?? String(localized: "up —")
        let latency =
            latencyMilliseconds.map { String(format: "%.0f ms", $0) }
            ?? String(localized: "latency —")
        return "\(down) · \(up) · \(latency)"
    }
}

enum ThroughputTester {
    /// Runs `networkQuality` in a cancellable child process. Cancelling the
    /// surrounding task stops the child instead of leaving it saturating the
    /// line after the user pressed Cancel or Clear.
    static func run(timeout: Int = 20) async throws -> ThroughputReport {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/bin/networkQuality")
        process.arguments = ["-c", "-s", "-M", String(max(5, min(timeout, 60)))]
        let stdout = Pipe()
        let stderr = Pipe()
        process.standardOutput = stdout
        process.standardError = stderr
        do {
            try process.run()
        } catch {
            throw NSError(
                domain: "LanFi.Throughput", code: 1,
                userInfo: [NSLocalizedDescriptionKey: error.localizedDescription])
        }

        let stdoutHandle = stdout.fileHandleForReading
        let stderrHandle = stderr.fileHandleForReading
        let outTask = Task.detached { stdoutHandle.readDataToEndOfFile() }
        let errTask = Task.detached { stderrHandle.readDataToEndOfFile() }
        let terminator = ThroughputProcessTerminator(process: process)
        do {
            try await withTaskCancellationHandler {
                while process.isRunning {
                    try await Task.sleep(nanoseconds: 100_000_000)
                    try Task.checkCancellation()
                }
            } onCancel: {
                terminator.terminate()
            }
        } catch {
            terminator.terminateAndWait()
            _ = await outTask.value
            _ = await errTask.value
            throw error
        }

        let data = await outTask.value
        let errorData = await errTask.value
        try Task.checkCancellation()
        let errorText = String(decoding: errorData, as: UTF8.self)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard process.terminationStatus == 0 else {
            throw NSError(
                domain: "LanFi.Throughput", code: Int(process.terminationStatus),
                userInfo: [
                    NSLocalizedDescriptionKey: errorText.isEmpty
                        ? "networkQuality failed." : errorText
                ])
        }
        guard let object = try JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw NSError(
                domain: "LanFi.Throughput", code: 1,
                userInfo: [
                    NSLocalizedDescriptionKey: "networkQuality returned no JSON."
                ])
        }
        return parse(object)
    }

    static func parse(_ object: [String: Any]) -> ThroughputReport {
        func number(_ keys: [String]) -> Double? {
            for key in keys {
                if let value = object[key] as? Double { return value }
                if let value = object[key] as? Int { return Double(value) }
                if let value = object[key] as? NSNumber { return value.doubleValue }
            }
            return nil
        }
        return ThroughputReport(
            downloadMbps: number(["dl_throughput", "download_throughput"]).map { $0 / 1_000_000 },
            uploadMbps: number(["ul_throughput", "upload_throughput"]).map { $0 / 1_000_000 },
            latencyMilliseconds: number(["idle_latency", "latency"]),
            responsiveness: number(["responsiveness"]),
            testedAt: Date()
        )
    }
}

/// Stops `networkQuality` with SIGTERM, waits briefly, then escalates to
/// SIGKILL so a cancelled test cannot leave a live child behind.
private final class ThroughputProcessTerminator: @unchecked Sendable {
    private let process: Process
    private let lock = NSLock()
    private var terminated = false

    init(process: Process) {
        self.process = process
    }

    func terminate() {
        lock.lock()
        if terminated {
            lock.unlock()
            return
        }
        terminated = true
        lock.unlock()
        guard process.isRunning else { return }
        process.terminate()
        let pid = process.processIdentifier
        DispatchQueue.global().asyncAfter(deadline: .now() + 2) { [process] in
            if process.isRunning { kill(pid, SIGKILL) }
        }
    }

    func terminateAndWait() {
        terminate()
        let deadline = Date().addingTimeInterval(3)
        while process.isRunning && Date() < deadline {
            usleep(50_000)
        }
        if process.isRunning {
            kill(process.processIdentifier, SIGKILL)
        }
        process.waitUntilExit()
    }
}

extension ThroughputReport {
    /// Apple's responsiveness (round trips per minute under load) mapped to a
    /// bufferbloat grade. Higher is better.
    var bufferbloatGrade: String? {
        guard let responsiveness else { return nil }
        switch responsiveness {
        case 1000...: return "A"
        case 500..<1000: return "B"
        case 200..<500: return "C"
        case 100..<200: return "D"
        default: return "F"
        }
    }

    var bufferbloatLabel: String? {
        guard let grade = bufferbloatGrade else { return nil }
        switch grade {
        case "A": return "A · Excellent"
        case "B": return "B · Good"
        case "C": return "C · Fair"
        case "D": return "D · Poor"
        default: return "F · Bad"
        }
    }
}
