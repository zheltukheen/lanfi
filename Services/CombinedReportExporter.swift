import Foundation
import LanFiCore

/// Renders `CombinedReport` as a self-contained HTML document (no scripts, no
/// external assets) so it opens in any browser and prints cleanly to PDF.
enum CombinedReportExporter {
    static func html(
        for report: CombinedReport, options: CombinedReportOptions = .all
    ) -> String {
        let report = options.anonymize ? CombinedReportAnonymizer.anonymize(report) : report
        var sections: [String] = []
        sections.append(summary(report, options: options))
        if let notes = report.branding?.notes { sections.append(brandingNotes(notes)) }
        if options.scan { sections.append(scanSection(report.scan)) }
        if options.decodedFields, !report.decodedFields.isEmpty {
            sections.append(decodedFieldsSection(report.decodedFields))
        }
        if options.survey, let survey = report.survey {
            sections.append(surveySection(survey))
        }
        if options.bands, !report.bands.isEmpty {
            sections.append(bandsSection(report.bands))
        }
        if options.findings {
            sections.append(
                findingsSection(CombinedReportBuilder.sortedFindings(report.findings)))
        }
        if options.reliability, let reliability = report.reliability {
            sections.append(reliabilitySection(reliability))
        }
        if options.handoff, let handoff = report.handoff {
            sections.append(handoffSection(handoff))
        }
        if options.drift, let drift = report.drift {
            sections.append(driftSection(drift))
        }
        if options.diagnostics {
            sections.append(
                diagnosticsSection(verdict: report.pathVerdict, rows: report.diagnostics))
        }
        if options.speedTests { sections.append(speedSection(report.speedTests)) }
        if options.events { sections.append(eventsSection(report.events)) }

        return """
            <!doctype html>
            <html lang="en">
            <head>
            <meta charset="utf-8">
            <title>LanFi report — \(escape(dateText(report.generatedAt)))</title>
            <style>
            body { font-family: -apple-system, "Helvetica Neue", Arial, sans-serif; margin: 32px; color: #1c1c1e; }
            h1 { font-size: 22px; margin: 0 0 4px; }
            h2 { font-size: 15px; margin: 28px 0 8px; text-transform: uppercase; letter-spacing: 0.06em; color: #6b6b70; }
            h3 { font-size: 13px; margin: 16px 0 6px; }
            details.ap { border-bottom: 1px solid #e5e5ea; padding: 5px 8px; font-size: 12px; }
            details.ap summary { cursor: pointer; }
            details.ap p { margin: 4px 0 2px 16px; color: #6b6b70; }
            .meta { color: #6b6b70; font-size: 12px; }
            table { border-collapse: collapse; width: 100%; font-size: 12px; }
            th, td { text-align: left; padding: 5px 8px; border-bottom: 1px solid #e5e5ea; }
            th { color: #6b6b70; font-weight: 600; }
            .critical { color: #c0392b; font-weight: 600; }
            .warning { color: #b9770e; font-weight: 600; }
            .info { color: #2e86c1; font-weight: 600; }
            .ok { color: #1e8449; font-weight: 600; }
            .tiles { display: flex; gap: 24px; margin-top: 12px; }
            .tile strong { display: block; font-size: 20px; }
            .tile span { color: #6b6b70; font-size: 12px; }
            footer { margin-top: 32px; color: #8e8e93; font-size: 11px; }
            </style>
            </head>
            <body>
            <h1>\(escape(report.branding?.title ?? "LanFi combined report"))</h1>
            <div class="meta">\(brandingLine(report))Generated \(escape(dateText(report.generatedAt))) · Everything below was captured locally on this Mac.</div>
            \(sections.joined(separator: "\n"))
            <footer>LanFi · read-only Wi-Fi analysis, no telemetry.</footer>
            </body>
            </html>
            """
    }

    // MARK: - Sections

    private static func summary(
        _ report: CombinedReport, options: CombinedReportOptions
    ) -> String {
        var tiles: [String] = []
        if options.scan {
            tiles.append(
                "<div class=\"tile\"><strong>\(report.networkCount)</strong><span>networks in scan</span></div>")
            tiles.append(
                "<div class=\"tile\"><strong>\(report.averageQuality)</strong><span>average quality</span></div>")
        }
        if options.findings {
            tiles.append(
                "<div class=\"tile\"><strong>\(report.findings.count)</strong><span>security findings</span></div>")
        }
        if options.diagnostics {
            tiles.append(
                "<div class=\"tile\"><strong>\(report.diagnostics.count)</strong><span>diagnostic checks</span></div>")
        }
        guard !tiles.isEmpty else { return "" }
        return "<div class=\"tiles\">\n" + tiles.joined(separator: "\n") + "\n</div>"
    }

    private static func brandingLine(_ report: CombinedReport) -> String {
        guard let client = report.branding?.clientName else { return "" }
        return "Prepared for \(escape(client)) · "
    }

    private static func brandingNotes(_ notes: String) -> String {
        section("Notes", "<p>\(escape(notes).replacingOccurrences(of: "\n", with: "<br>"))</p>")
    }

    private static func scanSection(_ rows: [CombinedReport.ScanRow]) -> String {
        guard !rows.isEmpty else { return section("Scan", "<p>No networks in the current scan.</p>") }
        let body = rows.map { row in
            """
            <tr><td>\(escape(row.ssid))</td><td>\(escape(row.alias ?? "—"))</td>\
            <td>\(escape(row.bssid))</td><td>\(escape(row.band))</td>\
            <td>\(row.channel)</td><td>\(row.widthMHz) MHz</td><td>\(row.signal) dBm</td>\
            <td>\(row.quality.map(String.init) ?? "—")</td><td>\(escape(row.security))</td></tr>
            """
        }.joined()
        return section(
            "Scan",
            """
            \(table(
                ["SSID", "Alias", "BSSID", "Band", "Channel", "Width", "Signal", "Quality", "Security"],
                body))
            """)
    }

    /// Per-band slices of the survey walk, beside the blended summary.
    private static func bandsSection(_ rows: [CombinedReport.BandRow]) -> String {
        let body = rows.map { row in
            """
            <tr><td>\(escape(row.band))</td><td>\(row.sampleCount)</td>\
            <td>\(row.averageRSSI.map { "\($0) dBm" } ?? "—")</td>\
            <td>\(escape(row.range))</td></tr>
            """
        }.joined()
        return section(
            "Survey bands", table(["Band", "Samples", "Average", "Range"], body))
    }

    /// G4: the catalogue's rows, as stable keys with their decoded values.
    private static func decodedFieldsSection(_ rows: [CombinedReport.FieldRow]) -> String {
        let body = rows.map { row in
            """
            <tr><td>\(escape(row.ssid))</td><td>\(escape(row.bssid))</td>\
            <td>\(escape(row.key))</td><td>\(escape(row.label))</td>\
            <td>\(escape(row.value))</td></tr>
            """
        }.joined()
        return section(
            "Decoded fields",
            """
            \(table(["SSID", "BSSID", "Key", "Field", "Value"], body))
            """)
    }

    private static func surveySection(_ survey: CombinedReport.SurveySummary) -> String {
        let average = survey.averageRSSI.map { "\($0) dBm" } ?? "—"
        let weakest = survey.weakestRSSI.map { "\($0) dBm" } ?? "—"
        let strongest = survey.strongestRSSI.map { "\($0) dBm" } ?? "—"
        return section(
            "Survey",
            """
            <p><strong>\(escape(survey.name))</strong> · \(survey.sampleCount) samples</p>
            \(legacyHTML(survey))
            \(roamingHTML(survey))
            \(accessPointsHTML(survey))
            \(verdictHTML(survey))
            \(table(
                ["Average", "Strongest", "Weakest"],
                "<tr><td>\(average)</td><td>\(strongest)</td><td>\(weakest)</td></tr>"))
            """)
    }

    /// G13: the roaming simulation over the placed APs, labelled as a prediction.
    private static func roamingHTML(_ survey: CombinedReport.SurveySummary) -> String {
        guard let summary = survey.roamingSummary else { return "" }
        return "<p>Roaming simulation: \(escape(summary)) (predicted from placed APs).</p>"
    }

    /// The placed APs, one disclosure row each: clicking a row opens where it
    /// sits on the plan and what radio it is. Native `<details>`, so the report
    /// stays one self-contained file with no script.
    private static func accessPointsHTML(_ survey: CombinedReport.SurveySummary) -> String {
        guard !survey.accessPoints.isEmpty else { return "" }
        let rows = survey.accessPoints.map { ap -> String in
            let pattern =
                ap.pattern == "omni"
                ? "Omni"
                : "\(ap.pattern.capitalized) \(Int(ap.beamwidthDegrees.rounded()))°"
            return """
                <details class="ap"><summary><strong>\(escape(ap.name))</strong> · \(escape(ap.band)) · \
                ch \(ap.channel) · \(number(ap.txPowerDbm)) dBm</summary>
                <p>Antenna: \(escape(pattern)) · heading \(Int(ap.headingDegrees.rounded()))° · \
                placed at \(ap.xPercent)% across, \(ap.yPercent)% down the plan.</p></details>
                """
        }.joined(separator: "\n")
        return "<h3>Access points</h3>\n\(rows)"
    }

    /// G7: a survey point taken on an 802.11b-only BSSID is a coverage problem
    /// even when its RSSI passes, so it gets its own line.
    private static func legacyHTML(_ survey: CombinedReport.SurveySummary) -> String {
        guard survey.legacySampleCount > 0 else { return "" }
        return
            "<p class=\"warning\">\(survey.legacySampleCount) of \(survey.sampleCount) samples were taken on an 802.11b-only BSSID (legacy rates).</p>"
    }

    /// G9: the requirement and its verdict, or nothing at all when the survey
    /// has no pass/fail profile.
    private static func verdictHTML(_ survey: CombinedReport.SurveySummary) -> String {
        guard let verdict = survey.verdict else { return "" }
        let requirement =
            survey.requirementSummary.map {
                "<p>Requirement: \(escape($0))</p>"
            } ?? ""
        return requirement + "<p><strong>\(escape(verdict))</strong></p>"
    }

    private static func findingsSection(_ findings: [CombinedReport.Finding]) -> String {
        guard !findings.isEmpty else {
            return section("Security", "<p>No security findings in this scan.</p>")
        }
        let body = findings.map { finding in
            let css = finding.severity.lowercased()
            return
                "<tr><td class=\"\(css)\">\(escape(finding.severity))</td><td>\(escape(finding.title))</td>"
                + "<td>\(escape(finding.detail))</td><td>\(escape(finding.bssid))</td></tr>"
        }.joined()
        return section(
            "Security",
            """
            \(table(["Severity", "Finding", "Detail", "BSSID"], body))
            """)
    }

    private static func reliabilitySection(_ summary: CombinedReport.ReliabilitySummary) -> String {
        var body = "<p class=\"meta\">\(escape(summary.detail))</p>"
        if summary.problems.isEmpty {
            body += "<p>No disconnects, failed roams or weak stretches in this window.</p>"
        } else {
            let rows = summary.problems.map { problem in
                "<tr><td>\(escape(problem.title))</td><td>\(problem.count)</td>"
                    + "<td>\(escape(problem.range))</td></tr>"
            }.joined()
            body += table(["Problem", "Times", "When"], rows)
        }
        return section("Reliability — \(summary.grade)", body)
    }

    /// G35: the handoff log, newest first, so the sticky-corridor story reads
    /// from the top. Dwell is time on the old BSSID, not the whole walk.
    private static func handoffSection(_ summary: CombinedReport.HandoffSummary) -> String {
        var body = "<p class=\"meta\">\(summary.sampleCount) samples over \(duration(summary.observedSeconds))"
        if let typical = summary.typicalRSSI {
            body += " · typical handoff at \(typical) dBm"
        }
        body += "</p>"
        if summary.pauseCount > 0 {
            body +=
                "<p class=\"meta\">\(summary.pauseCount) walk pauses longer than a minute (no sample, not a measured dropout).</p>"
        }
        if summary.steps.isEmpty {
            body += "<p>The Mac stayed on one BSSID for the whole walk.</p>"
        } else {
            let rows = summary.steps.reversed().map { step in
                "<tr><td>\(escape(dateText(step.at)))</td><td>\(escape(step.fromBSSID))</td>"
                    + "<td>\(escape(step.toBSSID))</td><td>\(step.rssiAtHandoff) dBm</td>"
                    + "<td>\(step.rssiAfter) dBm</td><td>\(duration(step.dwellSeconds))</td>"
                    + "<td>\(escape(step.note))</td></tr>"
            }.joined()
            body += table(
                ["When", "From", "To", "RSSI at handoff", "RSSI after", "Dwell", "Note"], rows)
        }
        return section("Roaming journal — \(summary.ssid)", body)
    }

    /// G36: the configuration changes since the newest saved snapshot.
    private static func driftSection(_ summary: CombinedReport.DriftSummary) -> String {
        var body =
            "<p class=\"meta\">Baseline \(escape(summary.baselineLabel)) saved \(escape(dateText(summary.baselineAt))) · "
            + "\(summary.appearedCount) appeared · \(summary.disappearedCount) disappeared.</p>"
        if summary.rows.isEmpty {
            body += "<p>No channel, width, security, band or SSID change since the baseline.</p>"
        } else {
            let rows = summary.rows.map { row in
                let change =
                    row.isRegression
                    ? "<span class=\"critical\">Regression</span>" : "Changed"
                return "<tr><td>\(escape(row.field))</td><td>\(escape(row.ssid))</td>"
                    + "<td>\(escape(row.bssid))</td><td>\(escape(row.from))</td>"
                    + "<td>\(escape(row.to))</td><td>\(change)</td></tr>"
            }.joined()
            body += table(["Field", "SSID", "BSSID", "From", "To", "Change"], rows)
        }
        return section("Configuration drift — \(summary.baselineLabel)", body)
    }

    private static func duration(_ seconds: Int) -> String {
        TimeFormat.duration(TimeInterval(seconds))
    }

    private static func diagnosticsSection(
        verdict: CombinedReport.PathVerdict?, rows: [CombinedReport.DiagnosticRow]
    ) -> String {
        guard !rows.isEmpty || verdict != nil else {
            return section("Diagnostics", "<p>No diagnostics have been run.</p>")
        }
        var body = ""
        if let verdict {
            body += "<p><strong>Where the problem is:</strong> \(escape(verdict.owner))</p>"
            if let failure = verdict.firstFailure {
                body += "<p class=\"meta\">First layer that failed: \(escape(failure))</p>"
            }
            let layerRows = verdict.layers.map { layer in
                let css: String
                switch layer.passed {
                case .some(true): css = "ok"
                case .some(false): css = "critical"
                case .none: css = "meta"
                }
                return "<tr><td>\(escape(layer.layer))</td>"
                    + "<td class=\"\(css)\">\(escape(CombinedReport.PathVerdict.status(for: layer.passed)))</td>"
                    + "<td>\(escape(layer.detail))</td></tr>"
            }.joined()
            body +=
                table(["Layer", "Result", "Evidence"], layerRows)
        }
        if !rows.isEmpty {
            let checkRows = rows.map { row in
                "<tr><td>\(escape(row.title))</td><td>\(escape(row.status))</td>"
                    + "<td>\(escape(row.value))</td><td>\(escape(row.detail))</td></tr>"
            }.joined()
            body += table(["Check", "Status", "Value", "Detail"], checkRows)
        }
        return section("Diagnostics", body)
    }

    private static func speedSection(_ rows: [CombinedReport.SpeedRow]) -> String {
        guard !rows.isEmpty else {
            return section("Speed history", "<p>No speed tests stored.</p>")
        }
        let body = rows.reversed().map { row in
            "<tr><td>\(escape(dateText(row.at)))</td>"
                + "<td>\(row.downloadMbps.map { String(format: "%.0f", $0) } ?? "—")</td>"
                + "<td>\(row.uploadMbps.map { String(format: "%.0f", $0) } ?? "—")</td>"
                + "<td>\(row.latencyMilliseconds.map { String(format: "%.0f", $0) } ?? "—")</td>"
                + "<td>\(escape(row.grade ?? "—"))</td></tr>"
        }.joined()
        return section(
            "Speed history",
            """
            \(table(
                ["When", "Down (Mbps)", "Up (Mbps)", "Latency (ms)", "Bufferbloat"], body))
            """)
    }

    private static func eventsSection(_ rows: [CombinedReport.EventRow]) -> String {
        guard !rows.isEmpty else {
            return section("Monitor events", "<p>No Wi-Fi Monitor events recorded.</p>")
        }
        let body = rows.reversed().map { row in
            "<tr><td>\(escape(dateText(row.at)))</td><td>\(escape(row.kind))</td>"
                + "<td>\(escape(row.detail))</td></tr>"
        }.joined()
        return section(
            "Monitor events",
            """
            \(table(["When", "Event", "Detail"], body))
            """)
    }

    // MARK: - Helpers

    /// One table shell for every section: the report had eight hand-written
    /// table blocks, and they drifted in whitespace and wrapping.
    private static func table(_ headers: [String], _ rows: String) -> String {
        let head = headers.map { "<th>\($0)</th>" }.joined()
        return "<table><thead><tr>\(head)</tr></thead><tbody>\(rows)</tbody></table>"
    }

    private static func section(_ title: String, _ body: String) -> String {
        "<h2>\(escape(title))</h2>\n\(body)"
    }

    static func escape(_ value: String) -> String {
        value.htmlEscaped
    }

    private static func number(_ value: Double) -> String {
        value == value.rounded()
            ? String(Int(value)) : String(format: "%.1f", value)
    }

    private static func dateText(_ date: Date) -> String {
        TimeFormat.reportDateTime.string(from: date)
    }
}
