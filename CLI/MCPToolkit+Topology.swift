import Foundation
import LanFiCore

extension MCPToolkit {
    // MARK: - Handover document

    /// The combined report as Markdown, so an agent can hand over the same
    /// document the app exports. Drift compares against the newest saved
    /// snapshot; the handoff log needs the app's monitor samples, and the CLI
    /// has none, so that section is left out instead of invented.
    static func report(_ arguments: [String: Any]) -> MCPToolOutcome {
        do {
            let scan = try ScanExport.loadDefault(string(arguments, "path"))
            let drift = ScanSnapshotStore().load()
                .max(by: { $0.createdAt < $1.createdAt })
                .map { ConfigDriftReport.build(baseline: $0, current: scan.networks) }
            let report = scan.combinedReport(driftReport: drift)
            var options = CombinedReportOptions.all
            options.handoff = false
            options.anonymize = flag(arguments, "anonymize")
            return .ok(
                CombinedReportMarkdownExporter.markdown(for: report, options: options))
        } catch {
            return .error(error.localizedDescription)
        }
    }

    // MARK: - Wi-Fi 7 topology and drift

    /// Multi-link APs, 6 GHz neighbours from the RNR and configuration drift in
    /// one answer, so an agent gets the whole topology without three calls.
    /// Every value is what the scan can measure; a link or a neighbour the scan
    /// did not see is reported as not seen, never as absent.
    static func topology(_ arguments: [String: Any]) -> MCPToolOutcome {
        do {
            let scan = try ScanExport.loadDefault(string(arguments, "path"))
            let graph = APMLDGraph.report(networks: scan.networks)
            let neighbours = RNRMap.entries(in: scan.networks)

            var payload: [String: Any] = [
                "multiLink": graph.groups.map { group in
                    [
                        "apMLD": group.apMLD,
                        "ssid": group.ssid,
                        "visibleLinks": group.visibleCount,
                        "links": group.links.map { link in
                            [
                                "linkID": link.linkID as Any,
                                "bssid": link.bssid,
                                "channel": link.channel as Any,
                                "signalDbm": link.signal as Any,
                                "seenNow": link.seenNow,
                            ] as [String: Any]
                        },
                    ] as [String: Any]
                },
                "linkConflicts": graph.conflicts.map { conflict in
                    [
                        "apMLD": conflict.apMLD,
                        "linkID": conflict.linkID,
                        "bssids": conflict.bssids,
                    ] as [String: Any]
                },
                "sixGHzNeighbours": neighbours.map { entry in
                    [
                        "reportedBy": entry.reportingSSID,
                        "reporterBSSID": entry.reportingBSSID,
                        "operatingClass": entry.neighbor.operatingClass,
                        "channel": entry.neighbor.channel,
                        "bssid": entry.neighbor.bssid as Any,
                        "psdDbmPerMHz": entry.neighbor.psd20MHz as Any,
                        "mldParameters": entry.neighbor.mldParameters as Any,
                        "seenNow": entry.isVisible,
                        "signalDbm": entry.visibleSignal as Any,
                    ] as [String: Any]
                },
                "notes": [
                    "A scan sees beacons, not the link the client uses.",
                    "A neighbour report is not a coverage measurement; a short SSID is a hash, not the SSID.",
                ],
            ]

            if let baseline = ScanSnapshotStore().load().max(by: { $0.createdAt < $1.createdAt }) {
                let drift = ConfigDriftReport.build(baseline: baseline, current: scan.networks)
                payload["configDrift"] =
                    [
                        "baselineLabel": drift.baselineLabel,
                        "baselineAt": ISO8601DateFormatter().string(from: drift.baselineCreatedAt),
                        "changes": drift.changes.map { change in
                            [
                                "field": change.field.rawValue,
                                "ssid": change.ssid,
                                "bssid": change.bssid,
                                "from": change.from,
                                "to": change.to,
                                "regression": change.isRegression,
                            ] as [String: Any]
                        },
                        "regressions": drift.regressionCount,
                        "appearedBSSIDs": drift.appearedCount,
                        "disappearedBSSIDs": drift.disappearedCount,
                    ] as [String: Any]
            } else {
                payload["configDrift"] = NSNull()
                payload["configDriftNote"] =
                    "No saved scan exists, so there is no baseline to compare."
            }

            return .json(payload)
        } catch {
            return .error(error.localizedDescription)
        }
    }
}
