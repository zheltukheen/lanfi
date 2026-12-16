import AppKit
import Foundation
import UniformTypeIdentifiers
import LanFiCore

/// The printable "is it my Wi-Fi or my provider?" report: the layered verdict,
/// every check, the link snapshot and the recent runs in one self-contained
/// HTML file. The document has no script and no external asset, so it prints
/// cleanly to PDF and can be sent to an internet provider as evidence.
enum PathReportExporter {
    static func html(
        for report: DiagnosticsReport,
        history: [DiagnosticsReport] = [],
        wifiEvents: [MonitorEvent] = []
    ) -> String {
        var sections: [String] = []
        sections.append(verdictSection(report))
        sections.append(checksSection(report))
        sections.append(linkSection(report.snapshot))
        let timeline = timelineSection(history: history, events: wifiEvents)
        if !timeline.isEmpty { sections.append(timeline) }
        let generated = TimeFormat.reportDateTime.string(from: report.startedAt)
        return """
            <!doctype html>
            <html lang="en">
            <head>
            <meta charset="utf-8">
            <title>LanFi path report — \(escape(generated))</title>
            <style>
            body { font-family: -apple-system, "Helvetica Neue", Arial, sans-serif; margin: 32px; color: #1c1c1e; }
            h1 { font-size: 22px; margin: 0 0 4px; }
            h2 { font-size: 15px; margin: 28px 0 8px; text-transform: uppercase; letter-spacing: 0.06em; color: #6b6b70; }
            .meta { color: #6b6b70; font-size: 12px; }
            .owner { font-size: 16px; font-weight: 600; margin: 0 0 10px; }
            .ok { color: #1e8449; font-weight: 600; }
            .bad { color: #c0392b; font-weight: 600; }
            .muted { color: #8e8e93; }
            table { border-collapse: collapse; width: 100%; font-size: 12px; }
            th, td { text-align: left; padding: 5px 8px; border-bottom: 1px solid #e5e5ea; vertical-align: top; }
            th { color: #6b6b70; font-weight: 600; }
            em { color: #6b6b70; font-style: normal; }
            footer { margin-top: 32px; color: #8e8e93; font-size: 11px; }
            </style>
            </head>
            <body>
            <h1>Internet path report</h1>
            <div class="meta">Measured \(escape(generated)) · Everything below was measured locally on this Mac.</div>
            \(sections.joined(separator: "\n"))
            <footer>LanFi · read-only network checks, no telemetry.</footer>
            </body>
            </html>
            """
    }

    /// The save-panel half of the export, called from the Internet Check screen.
    @MainActor
    static func exportPDF(report: DiagnosticsReport, history: [DiagnosticsReport]) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.pdf]
        panel.canCreateDirectories = true
        panel.nameFieldStringValue =
            "LanFi-path-report-\(TimeFormat.day.string(from: report.startedAt)).pdf"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        let wifiEvents = monitorEvents(
            around: history + [report], events: MonitorStore().load().events)
        Task {
            do {
                let data = try await HTMLPDFExporter.pdf(
                    html: html(for: report, history: history, wifiEvents: wifiEvents))
                try data.write(to: url)
            } catch {
                let alert = NSAlert()
                alert.messageText = String(localized: "Could not export the PDF")
                alert.informativeText = error.localizedDescription
                alert.runModal()
            }
        }
    }

    // MARK: - Sections

    private static func verdictSection(_ report: DiagnosticsReport) -> String {
        guard let diagnosis = report.pathDiagnosis else {
            return section(
                "Where the problem is",
                "<p class=\"meta\">This run has no layered path verdict.</p>")
        }
        let rows = diagnosis.checks.map { check -> String in
            let status: String
            let css: String
            switch check.passed {
            case .some(true):
                status = "Pass"
                css = "ok"
            case .some(false):
                status = "Fail"
                css = "bad"
            case .none:
                status = "Not measured"
                css = "muted"
            }
            return "<tr><td class=\"\(css)\">\(status)</td>"
                + "<td>\(escape(check.layer.title))</td>"
                + "<td>\(escape(check.detail))</td></tr>"
        }.joined()
        let body =
            "<p class=\"owner\">\(escape(diagnosis.owner.title))</p>"
            + table(["Result", "Layer", "Evidence"], rows)
        return section("Where the problem is", body)
    }

    private static func checksSection(_ report: DiagnosticsReport) -> String {
        guard !report.checks.isEmpty else {
            return section("Checks", "<p class=\"meta\">No checks in this run.</p>")
        }
        let rows = report.checks.map { check -> String in
            var detail = escape(check.detail)
            if let recommendation = check.recommendation {
                detail += "<br><em>\(escape(recommendation))</em>"
            }
            return "<tr><td>\(escape(check.title))</td>"
                + "<td>\(escape(check.status.label))</td>"
                + "<td>\(escape(check.value))</td>"
                + "<td>\(detail)</td></tr>"
        }.joined()
        return section("Checks", table(["Check", "Status", "Value", "Detail"], rows))
    }

    private static func linkSection(_ snapshot: LinkSnapshot) -> String {
        var rows: [String] = []
        rows.append(row("SSID", snapshot.ssid))
        rows.append(row("BSSID", snapshot.bssid))
        rows.append(row("Signal", snapshot.rssi.map { "\($0) dBm" }))
        rows.append(row("Noise", snapshot.noise.map { "\($0) dBm" }))
        rows.append(row("SNR", snapshot.snr.map { "\($0) dB" }))
        rows.append(row("Channel", snapshot.channel.map(String.init)))
        rows.append(row("Band", snapshot.band))
        rows.append(row("Width", snapshot.widthMHz.map { "\($0) MHz" }))
        rows.append(row("Transmit rate", snapshot.transmitRateMbps.map { formatted($0) + " Mbps" }))
        rows.append(row("Security", snapshot.security))
        rows.append(row("Router", snapshot.router))
        rows.append(row("DNS servers", snapshot.dnsServers.joined(separator: ", ")))
        rows.append(row("IPv4", snapshot.ipv4Addresses.joined(separator: ", ")))
        rows.append(row("IPv6", snapshot.ipv6Addresses.joined(separator: ", ")))
        return section("Link", table(["Field", "Value"], rows.joined()))
    }

    /// Monitor events within an hour of the earliest and the latest run, so a
    /// roam or a disconnect lands next to the check it explains. Capped so a
    /// long outage does not turn the report into an event dump.
    static func monitorEvents(
        around reports: [DiagnosticsReport], events: [MonitorEvent]
    ) -> [MonitorEvent] {
        let times = reports.map(\.startedAt)
        guard let first = times.min(), let last = times.max() else { return [] }
        let start = first.addingTimeInterval(-3600)
        let end = last.addingTimeInterval(3600)
        return
            events
            .filter { $0.at >= start && $0.at <= end }
            .sorted { $0.at < $1.at }
            .suffix(60)
            .map { $0 }
    }

    private static func timelineSection(
        history: [DiagnosticsReport], events: [MonitorEvent]
    ) -> String {
        let entries = PathTimeline.merged(history: history, events: events)
        guard !entries.isEmpty else { return "" }
        let rows = entries.map { entry -> String in
            let when = TimeFormat.reportDateTime.string(from: entry.at)
            switch entry.source {
            case .run(let point):
                let result: String
                if point.failedChecks > 0 {
                    result = "\(point.failedChecks) failed"
                } else if point.warningChecks > 0 {
                    result = "\(point.warningChecks) warnings"
                } else {
                    result = "all passed"
                }
                return "<tr><td>\(escape(when))</td><td>Internet Check</td>"
                    + "<td>\(escape(point.owner.title))</td>"
                    + "<td>\(escape(result))</td></tr>"
            case .event(let kind, let detail):
                return "<tr><td>\(escape(when))</td><td>\(escape(kind))</td>"
                    + "<td></td><td>\(escape(detail))</td></tr>"
            }
        }.joined()
        return section("Timeline", table(["When", "Source", "Result", "Detail"], rows))
    }

    // MARK: - Helpers

    private static func row(_ label: String, _ value: String?) -> String {
        guard let value, !value.isEmpty else { return "" }
        return "<tr><td>\(escape(label))</td><td>\(escape(value))</td></tr>"
    }

    private static func table(_ headers: [String], _ rows: String) -> String {
        let head = headers.map { "<th>\(escape($0))</th>" }.joined()
        return "<table><thead><tr>\(head)</tr></thead><tbody>\(rows)</tbody></table>"
    }

    private static func section(_ title: String, _ body: String) -> String {
        "<h2>\(escape(title))</h2>\n\(body)"
    }

    private static func formatted(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(format: "%.1f", value)
    }

    private static func escape(_ value: String) -> String {
        value.htmlEscaped
    }
}
