import Foundation
import LanFiCore

extension MCPToolkit {
    static func iperf3(_ arguments: [String: Any]) async -> MCPToolOutcome {
        do {
            let host = try hostArgument(arguments)
            let port = UInt16(clamping: max(1, min(int(arguments, "port") ?? 5201, 65_535)))
            let duration = max(1, min(int(arguments, "duration") ?? 5, 120))
            let direction =
                Iperf3Direction(rawValue: (string(arguments, "direction") ?? "upload").lowercased())
                ?? .upload
            let report = try await Iperf3Runner().run(
                host: host, port: port, durationSeconds: duration, direction: direction)
            return .json([
                "host": report.host,
                "port": Int(report.port),
                "direction": report.direction.rawValue,
                "headlineMbps": report.headlineMegabitsPerSecond as Any,
                "sentMbps": report.sentMegabitsPerSecond as Any,
                "receivedMbps": report.receivedMegabitsPerSecond as Any,
                "intervals": report.intervals.map {
                    [
                        "start": $0.start,
                        "end": $0.end,
                        "mbps": $0.megabitsPerSecond,
                    ] as [String: Any]
                },
            ])
        } catch {
            return .error(error.localizedDescription)
        }
    }

    static func speedTest(_ arguments: [String: Any]) async -> MCPToolOutcome {
        do {
            let timeout = max(5, min(int(arguments, "timeout") ?? 20, 60))
            let report = try await ThroughputTester.run(timeout: timeout)
            return .json([
                "downloadMbps": report.downloadMbps as Any,
                "uploadMbps": report.uploadMbps as Any,
                "latencyMs": report.latencyMilliseconds as Any,
                "responsiveness": report.responsiveness as Any,
                "grade": report.bufferbloatGrade as Any,
                "testedAt": ISOTime.string(from: report.testedAt),
            ])
        } catch {
            return .error(error.localizedDescription)
        }
    }

    static func uptime() -> MCPToolOutcome {
        let snapshot = UptimeStore().load()
        let checksByTarget = Dictionary(grouping: snapshot.checks, by: \.targetID)
        return .json([
            "targets": snapshot.targets.map { target in
                let checks = checksByTarget[target.id] ?? []
                let up = checks.filter(\.isUp).count
                return [
                    "name": target.name,
                    "address": target.address,
                    "kind": target.kind.rawValue,
                    "enabled": target.enabled,
                    "intervalMinutes": target.intervalMinutes,
                    "checks": checks.count,
                    "upPercent": checks.isEmpty
                        ? NSNull() : Double(up) / Double(checks.count) * 100,
                    "lastCheck": checks.last.map {
                        [
                            "at": ISOTime.string(from: $0.at),
                            "up": $0.isUp,
                            "latencyMs": $0.latencyMilliseconds as Any,
                            "detail": $0.detail as Any,
                        ] as [String: Any]
                    } ?? NSNull(),
                ] as [String: Any]
            }
        ])
    }

    static func diagnostics() -> MCPToolOutcome {
        guard let report = DiagnosticsHistoryStore().load().last else {
            return .error(
                "No diagnostics report yet. Run Internet Check in LanFi once.")
        }
        return .json(diagnosticsPayload(report))
    }

    /// The report as JSON for an agent: the flat check list plus the layered
    /// path verdict, so it can say who the evidence points at, not only which
    /// check failed. A layer that was not measured keeps a null, never a pass.
    static func diagnosticsPayload(_ report: DiagnosticsReport) -> [String: Any] {
        var payload: [String: Any] = [
            "startedAt": ISOTime.string(from: report.startedAt),
            "summary": report.summary,
            "overall": report.overall.rawValue,
            "healthScore": report.healthScore,
            "checks": report.checks.map {
                [
                    "id": $0.id,
                    "title": $0.title,
                    "status": $0.status.rawValue,
                    "value": $0.value,
                    "detail": $0.detail,
                ] as [String: Any]
            },
        ]
        if let diagnosis = report.pathDiagnosis {
            payload["pathDiagnosis"] = pathDiagnosisPayload(diagnosis)
        }
        return payload
    }

    private static func pathDiagnosisPayload(_ diagnosis: PathDiagnosis) -> [String: Any] {
        var result: [String: Any] = [
            "owner": diagnosis.owner.rawValue,
            "ownerTitle": diagnosis.owner.title,
            "layers": diagnosis.checks.map { check -> [String: Any] in
                [
                    "layer": check.layer.rawValue,
                    "title": check.layer.title,
                    "passed": check.passed.map { $0 as Any } ?? NSNull(),
                    "detail": check.detail,
                ]
            },
            "firstFailure": diagnosis.firstFailure?.rawValue ?? NSNull(),
        ]
        if let signals = diagnosis.signals {
            result["signals"] = [
                "rssi": signals.rssi.map { $0 as Any } ?? NSNull(),
                "snr": signals.snr.map { $0 as Any } ?? NSNull(),
                "gatewayMs": signals.gatewayMs.map { $0 as Any } ?? NSNull(),
                "upstreamMs": signals.upstreamMs.map { $0 as Any } ?? NSNull(),
                "lossPercent": signals.lossPercent.map { $0 as Any } ?? NSNull(),
                "dnsMs": signals.dnsMs.map { $0 as Any } ?? NSNull(),
                "tlsMs": signals.tlsMs.map { $0 as Any } ?? NSNull(),
                "firstByteMs": signals.firstByteMs.map { $0 as Any } ?? NSNull(),
            ]
        }
        return result
    }

    static func info() -> MCPToolOutcome {
        let url = MCPPaths.liveSnapshotURL
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        let modified = attributes?[.modificationDate] as? Date
        return .json([
            "liveSnapshot": url.path,
            "liveSnapshotExists": FileManager.default.fileExists(atPath: url.path),
            "liveSnapshotModified": modified.map {
                ISOTime.string(from: $0) as Any
            } ?? NSNull(),
            "note":
                "Keep LanFi running to refresh the live snapshot. Pass `path` to any scan tool to analyse an exported scan JSON instead.",
        ])
    }
}
