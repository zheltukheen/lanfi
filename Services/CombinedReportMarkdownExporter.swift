import Foundation
import LanFiCore

/// G34 — the combined report as Markdown.
///
/// The HTML report is the handover document; Markdown is the version that can
/// be pasted into a ticket, a wiki or a chat. `anonymize` replaces SSIDs,
/// BSSIDs and MAC addresses with stable labels so the same evidence can be
/// shared without naming the network or the client.
enum CombinedReportMarkdownExporter {
    static func markdown(for report: CombinedReport, anonymize: Bool = false) -> String {
        var options = CombinedReportOptions.all
        options.anonymize = anonymize
        return markdown(for: report, options: options)
    }

    static func markdown(for report: CombinedReport, options: CombinedReportOptions) -> String {
        let report = options.anonymize ? CombinedReportAnonymizer.anonymize(report) : report
        var lines: [String] = []

        lines.append("# \(report.branding?.title ?? "LanFi combined report")")
        lines.append("")
        var meta = "Generated \(dateText(report.generatedAt)) · captured locally on this Mac."
        if let client = report.branding?.clientName {
            meta = "Prepared for \(client) · " + meta
        }
        lines.append("_\(meta)_")
        if let notes = report.branding?.notes {
            lines.append("")
            lines.append("## Notes")
            lines.append("")
            lines.append(notes)
        }

        lines.append("")
        lines.append("## Summary")
        lines.append("")
        lines.append("- **\(report.networkCount)** networks in scan")
        lines.append("- **\(report.averageQuality)** average quality")
        lines.append("- **\(report.findings.count)** security findings")
        lines.append("- **\(report.diagnostics.count)** diagnostic checks")

        if options.scan {
            lines.append("")
            lines.append("## Scan")
            lines.append("")
            lines.append(
                table(
                    ["SSID", "Alias", "BSSID", "Band", "Channel", "Width", "Signal", "Quality", "Security"],
                    report.scan.map { row in
                        [
                            row.ssid, row.alias ?? "—", row.bssid, row.band, String(row.channel),
                            "\(row.widthMHz) MHz", "\(row.signal) dBm",
                            row.quality.map(String.init) ?? "—", row.security,
                        ]
                    }))
        }

        if options.decodedFields, !report.decodedFields.isEmpty {
            lines.append("")
            lines.append("## Decoded fields")
            lines.append("")
            lines.append(
                table(
                    ["SSID", "BSSID", "Key", "Field", "Value"],
                    report.decodedFields.map { [$0.ssid, $0.bssid, $0.key, $0.label, $0.value] }))
        }

        if options.survey, let survey = report.survey {
            lines.append("")
            lines.append("## Survey — \(survey.name)")
            lines.append("")
            lines.append("- **\(survey.sampleCount)** samples")
            lines.append("- Average \(survey.averageRSSI.map { "\($0) dBm" } ?? "—")")
            lines.append("- Strongest \(survey.strongestRSSI.map { "\($0) dBm" } ?? "—")")
            lines.append("- Weakest \(survey.weakestRSSI.map { "\($0) dBm" } ?? "—")")
            if survey.legacySampleCount > 0 {
                lines.append(
                    "- \(survey.legacySampleCount) of \(survey.sampleCount) samples were taken on an 802.11b-only BSSID"
                )
            }
            if let requirement = survey.requirementSummary {
                lines.append("- Requirement: \(requirement)")
            }
            if let verdict = survey.verdict {
                lines.append("- **\(verdict)**")
            }
            if let roaming = survey.roamingSummary {
                lines.append("- Roaming simulation: \(roaming) (predicted from placed APs)")
            }
        }

        if options.bands, !report.bands.isEmpty {
            lines.append("")
            lines.append("## Survey bands")
            lines.append("")
            lines.append(
                table(
                    ["Band", "Samples", "Average", "Range"],
                    report.bands.map { row in
                        [
                            row.band, String(row.sampleCount),
                            row.averageRSSI.map { "\($0) dBm" } ?? "—", row.range,
                        ]
                    }))
        }

        if options.findings, report.findings.isEmpty {
            lines.append("")
            lines.append("## Security")
            lines.append("")
            lines.append("No security findings in this scan.")
        } else if options.findings {
            lines.append("")
            lines.append("## Security")
            lines.append("")
            lines.append(
                table(
                    ["Severity", "Finding", "Detail", "BSSID"],
                    CombinedReportBuilder.sortedFindings(report.findings).map {
                        [$0.severity, $0.title, $0.detail, $0.bssid]
                    }))
        }

        if options.reliability, let reliability = report.reliability {
            lines.append("")
            lines.append("## Reliability — \(reliability.grade)")
            lines.append("")
            lines.append(reliability.detail)
            if reliability.problems.isEmpty {
                lines.append("")
                lines.append("No disconnects, failed roams or weak stretches in this window.")
            } else {
                lines.append("")
                lines.append(
                    table(
                        ["Problem", "Times", "When"],
                        reliability.problems.map {
                            [$0.title, String($0.count), $0.range]
                        }))
            }
        }

        if options.handoff, let handoff = report.handoff {
            lines.append("")
            lines.append("## Roaming journal — \(handoff.ssid)")
            lines.append("")
            lines.append(
                "- **\(handoff.sampleCount)** samples over \(duration(handoff.observedSeconds))")
            lines.append(
                "- Typical handoff at \(handoff.typicalRSSI.map { "\($0) dBm" } ?? "—")"
            )
            if handoff.pauseCount > 0 {
                lines.append(
                    "- \(handoff.pauseCount) walk pauses longer than a minute (no sample, not a measured dropout)"
                )
            }
            if handoff.steps.isEmpty {
                lines.append("")
                lines.append("The Mac stayed on one BSSID for the whole walk.")
            } else {
                lines.append("")
                lines.append(
                    table(
                        [
                            "When", "From", "To", "RSSI at handoff", "RSSI after", "Dwell",
                            "Note",
                        ],
                        handoff.steps.reversed().map { step in
                            [
                                dateText(step.at), step.fromBSSID, step.toBSSID,
                                "\(step.rssiAtHandoff) dBm", "\(step.rssiAfter) dBm",
                                duration(step.dwellSeconds), step.note,
                            ]
                        }))
            }
        }

        if options.drift, let drift = report.drift {
            lines.append("")
            lines.append("## Configuration drift — \(drift.baselineLabel)")
            lines.append("")
            lines.append(
                "Baseline saved \(dateText(drift.baselineAt)) · \(drift.appearedCount) appeared · \(drift.disappearedCount) disappeared."
            )
            if drift.rows.isEmpty {
                lines.append("")
                lines.append("No channel, width, security, band or SSID change since the baseline.")
            } else {
                lines.append("")
                lines.append(
                    table(
                        ["Field", "SSID", "BSSID", "From", "To", "Change"],
                        drift.rows.map { row in
                            [
                                row.field, row.ssid, row.bssid, row.from, row.to,
                                row.isRegression ? "Regression" : "Changed",
                            ]
                        }))
            }
        }

        if options.diagnostics, !report.diagnostics.isEmpty || report.pathVerdict != nil {
            lines.append("")
            lines.append("## Diagnostics")
            if let verdict = report.pathVerdict {
                lines.append("")
                lines.append("**Where the problem is:** \(verdict.owner)")
                if let failure = verdict.firstFailure {
                    lines.append("")
                    lines.append("First layer that failed: \(failure)")
                }
                lines.append("")
                lines.append(
                    table(
                        ["Layer", "Result", "Evidence"],
                        verdict.layers.map { layer in
                            [
                                layer.layer,
                                CombinedReport.PathVerdict.status(for: layer.passed),
                                layer.detail,
                            ]
                        }))
            }
            if !report.diagnostics.isEmpty {
                lines.append("")
                lines.append(
                    table(
                        ["Check", "Status", "Value", "Detail"],
                        report.diagnostics.map { [$0.title, $0.status, $0.value, $0.detail] }))
            }
        }

        if options.speedTests, !report.speedTests.isEmpty {
            lines.append("")
            lines.append("## Speed history")
            lines.append("")
            lines.append(
                table(
                    ["When", "Down (Mbps)", "Up (Mbps)", "Latency (ms)", "Bufferbloat"],
                    report.speedTests.reversed().map { row in
                        [
                            dateText(row.at),
                            row.downloadMbps.map { String(format: "%.0f", $0) } ?? "—",
                            row.uploadMbps.map { String(format: "%.0f", $0) } ?? "—",
                            row.latencyMilliseconds.map { String(format: "%.0f", $0) } ?? "—",
                            row.grade ?? "—",
                        ]
                    }))
        }

        if options.events, !report.events.isEmpty {
            lines.append("")
            lines.append("## Monitor events")
            lines.append("")
            lines.append(
                table(
                    ["When", "Event", "Detail"],
                    report.events.reversed().map { [dateText($0.at), $0.kind, $0.detail] }))
        }

        lines.append("")
        lines.append("---")
        lines.append("LanFi · read-only Wi-Fi analysis, no telemetry.")
        return lines.joined(separator: "\n") + "\n"
    }

    // MARK: - Helpers

    private static func table(_ headers: [String], _ rows: [[String]]) -> String {
        var lines = ["| " + headers.map(cell).joined(separator: " | ") + " |"]
        lines.append("|" + headers.map { _ in " --- " }.joined(separator: "|") + "|")
        for row in rows {
            // Pad so a row shorter than the header still lines up.
            let padded = row + Array(repeating: "", count: max(0, headers.count - row.count))
            lines.append("| " + padded.prefix(headers.count).map(cell).joined(separator: " | ") + " |")
        }
        return lines.joined(separator: "\n")
    }

    private static func cell(_ value: String) -> String {
        value
            .replacingOccurrences(of: "|", with: "\\|")
            .replacingOccurrences(of: "\n", with: " ")
    }

    private static func duration(_ seconds: Int) -> String {
        TimeFormat.duration(TimeInterval(seconds))
    }

    private static func dateText(_ date: Date) -> String {
        TimeFormat.reportDateTime.string(from: date)
    }
}

/// Replaces the identifiers in a report with stable labels. The mapping is
/// built per report, so `Network 1` in the scan table is the same `Network 1`
/// in a finding and a decoded-field row.
enum CombinedReportAnonymizer {
    static func anonymize(_ report: CombinedReport) -> CombinedReport {
        var ssids: [String: String] = [:]
        var bssids: [String: String] = [:]
        var macs: [String: String] = [:]

        func networkLabel() -> String {
            String(format: String(localized: "Network %lld"), ssids.count + 1)
        }
        func apLabel() -> String {
            String(format: String(localized: "AP %lld"), bssids.count + 1)
        }
        func deviceLabel() -> String {
            String(format: String(localized: "Device %lld"), macs.count + 1)
        }

        for row in report.scan {
            if !row.ssid.isEmpty, ssids[row.ssid] == nil { ssids[row.ssid] = networkLabel() }
            if bssids[row.bssid] == nil { bssids[row.bssid] = apLabel() }
        }
        for row in report.decodedFields {
            if !row.ssid.isEmpty, ssids[row.ssid] == nil { ssids[row.ssid] = networkLabel() }
            if bssids[row.bssid] == nil { bssids[row.bssid] = apLabel() }
        }
        for finding in report.findings where bssids[finding.bssid] == nil {
            bssids[finding.bssid] = apLabel()
        }
        // G35 and G36 add addresses that no scan row carries, so register them
        // before the replacement list is built; the same AP keeps one label.
        if let handoff = report.handoff {
            if !handoff.ssid.isEmpty, ssids[handoff.ssid] == nil {
                ssids[handoff.ssid] = networkLabel()
            }
            for step in handoff.steps {
                for bssid in [step.fromBSSID, step.toBSSID] where bssids[bssid] == nil {
                    bssids[bssid] = apLabel()
                }
            }
        }
        if let drift = report.drift {
            for row in drift.rows {
                if !row.ssid.isEmpty, ssids[row.ssid] == nil { ssids[row.ssid] = networkLabel() }
                if !row.bssid.isEmpty, bssids[row.bssid] == nil { bssids[row.bssid] = apLabel() }
            }
        }

        /// Longest first so a BSSID is not half-replaced by a shorter SSID.
        let replacements: [(String, String)] =
            (ssids.map { ($0.key, $0.value) } + bssids.map { ($0.key, $0.value) })
            .filter { !$0.0.isEmpty }
            .sorted { $0.0.count > $1.0.count }

        func scrub(_ text: String) -> String {
            var result = text
            for (original, label) in replacements {
                result = result.replacingOccurrences(
                    of: original, with: label, options: [.caseInsensitive])
            }
            return scrubMACs(result, labels: &macs, next: deviceLabel)
        }

        return CombinedReport(
            generatedAt: report.generatedAt,
            branding: report.branding,
            networkCount: report.networkCount,
            averageQuality: report.averageQuality,
            scan: report.scan.map { row in
                CombinedReport.ScanRow(
                    ssid: ssids[row.ssid] ?? row.ssid,
                    alias: row.alias.map(scrub),
                    bssid: bssids[row.bssid] ?? row.bssid,
                    band: row.band,
                    channel: row.channel,
                    widthMHz: row.widthMHz,
                    signal: row.signal,
                    quality: row.quality,
                    security: row.security)
            },
            survey: report.survey.map { survey in
                CombinedReport.SurveySummary(
                    name: scrub(survey.name),
                    sampleCount: survey.sampleCount,
                    averageRSSI: survey.averageRSSI,
                    weakestRSSI: survey.weakestRSSI,
                    strongestRSSI: survey.strongestRSSI,
                    requirementSummary: survey.requirementSummary,
                    verdict: survey.verdict,
                    legacySampleCount: survey.legacySampleCount,
                    roamingSummary: survey.roamingSummary,
                    accessPoints: survey.accessPoints.map { ap in
                        CombinedReport.SurveySummary.AccessPointRow(
                            index: ap.index,
                            name: scrub(ap.name),
                            band: ap.band,
                            channel: ap.channel,
                            txPowerDbm: ap.txPowerDbm,
                            pattern: ap.pattern,
                            beamwidthDegrees: ap.beamwidthDegrees,
                            headingDegrees: ap.headingDegrees,
                            xPercent: ap.xPercent,
                            yPercent: ap.yPercent)
                    })
            },
            findings: report.findings.map { finding in
                CombinedReport.Finding(
                    severity: finding.severity,
                    title: scrub(finding.title),
                    detail: scrub(finding.detail),
                    bssid: bssids[finding.bssid] ?? finding.bssid)
            },
            diagnostics: report.diagnostics.map { row in
                CombinedReport.DiagnosticRow(
                    title: row.title, status: row.status, value: row.value,
                    detail: scrub(row.detail))
            },
            speedTests: report.speedTests.map { row in
                CombinedReport.SpeedRow(
                    at: row.at, downloadMbps: row.downloadMbps, uploadMbps: row.uploadMbps,
                    latencyMilliseconds: row.latencyMilliseconds, grade: row.grade)
            },
            events: report.events.map { row in
                CombinedReport.EventRow(at: row.at, kind: row.kind, detail: scrub(row.detail))
            },
            reliability: report.reliability,
            decodedFields: report.decodedFields.map { row in
                CombinedReport.FieldRow(
                    ssid: ssids[row.ssid] ?? row.ssid,
                    bssid: bssids[row.bssid] ?? row.bssid,
                    key: row.key, label: row.label, value: row.value)
            },
            bands: report.bands,
            handoff: report.handoff.map { handoff in
                CombinedReport.HandoffSummary(
                    ssid: ssids[handoff.ssid] ?? handoff.ssid,
                    sampleCount: handoff.sampleCount,
                    observedSeconds: handoff.observedSeconds,
                    pauseCount: handoff.pauseCount,
                    typicalRSSI: handoff.typicalRSSI,
                    steps: handoff.steps.map { step in
                        CombinedReport.HandoffRow(
                            at: step.at,
                            fromBSSID: bssids[step.fromBSSID] ?? step.fromBSSID,
                            toBSSID: bssids[step.toBSSID] ?? step.toBSSID,
                            rssiAtHandoff: step.rssiAtHandoff,
                            rssiAfter: step.rssiAfter,
                            dwellSeconds: step.dwellSeconds,
                            isWeakLanding: step.isWeakLanding,
                            isDrop: step.isDrop)
                    })
            },
            drift: report.drift.map { drift in
                CombinedReport.DriftSummary(
                    baselineLabel: scrub(drift.baselineLabel),
                    baselineAt: drift.baselineAt,
                    appearedCount: drift.appearedCount,
                    disappearedCount: drift.disappearedCount,
                    rows: drift.rows.map { row in
                        CombinedReport.DriftRow(
                            field: row.field,
                            ssid: ssids[row.ssid] ?? row.ssid,
                            bssid: bssids[row.bssid] ?? row.bssid,
                            from: row.from,
                            to: row.to,
                            isRegression: row.isRegression)
                    })
            },
            pathVerdict: report.pathVerdict)
    }

    private static func scrubMACs(
        _ text: String, labels: inout [String: String], next: () -> String
    ) -> String {
        let pattern = "(?:[0-9A-Fa-f]{2}:){5}[0-9A-Fa-f]{2}"
        guard let expression = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        var result = text
        // Replace from the end so earlier ranges stay valid.
        for match in expression.matches(in: text, range: range).reversed() {
            guard let swiftRange = Range(match.range, in: text) else { continue }
            let mac = String(text[swiftRange])
            let upper = mac.uppercased()
            if labels[upper] == nil { labels[upper] = next() }
            if let label = labels[upper], let current = Range(match.range, in: result) {
                result.replaceSubrange(current, with: label)
            }
        }
        return result
    }
}
