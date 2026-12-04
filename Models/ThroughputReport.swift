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
    static func run(timeout: Int = 20) async throws -> ThroughputReport {
        let result = try ChildProcessIO.runCapturingError(
            "/usr/bin/networkQuality", ["-c", "-s", "-M", String(max(5, min(timeout, 60)))])
        let data = result.stdout
        guard result.status == 0 else {
            let errorText = result.errorText
            throw NSError(
                domain: "LanFi.Throughput", code: Int(result.status),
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
