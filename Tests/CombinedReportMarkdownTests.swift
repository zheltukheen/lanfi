import XCTest

/// G34 — the Markdown report is paste-ready and the anonymizer never leaks an
/// identifier.
final class CombinedReportMarkdownTests: XCTestCase {
    private func report() -> CombinedReport {
        CombinedReport(
            generatedAt: Date(timeIntervalSince1970: 1_800_000_000),
            branding: CombinedReport.Branding(
                title: "Office handover", clientName: "Acme", notes: "After the AP swap."),
            networkCount: 1,
            averageQuality: 70,
            scan: [
                CombinedReport.ScanRow(
                    ssid: "Acme-Office", alias: "Lobby", bssid: "AA:BB:CC:DD:EE:FF",
                    band: "5 GHz", channel: 36, widthMHz: 80, signal: -55, quality: 82,
                    security: "WPA3")
            ],
            survey: nil,
            findings: [
                CombinedReport.Finding(
                    severity: "Warning", title: "Weak security on Acme-Office",
                    detail: "AA:BB:CC:DD:EE:FF runs WPA2.", bssid: "AA:BB:CC:DD:EE:FF")
            ],
            diagnostics: [
                CombinedReport.DiagnosticRow(
                    title: "DNS", status: "Pass", value: "12 ms", detail: "Resolver answers.")
            ],
            speedTests: [],
            events: [
                CombinedReport.EventRow(
                    at: Date(timeIntervalSince1970: 1_800_000_100), kind: "Roam",
                    detail: "Moved to AA:BB:CC:DD:EE:FF")
            ],
            reliability: nil,
            decodedFields: [
                CombinedReport.FieldRow(
                    ssid: "Acme-Office", bssid: "AA:BB:CC:DD:EE:FF",
                    key: "radio.frequency", label: "Frequency", value: "5180 MHz")
            ])
    }

    func testPlainReportKeepsIdentifiers() {
        let markdown = CombinedReportMarkdownExporter.markdown(for: report())
        XCTAssertTrue(markdown.contains("# Office handover"))
        XCTAssertTrue(markdown.contains("| Acme-Office |"))
        XCTAssertTrue(markdown.contains("AA:BB:CC:DD:EE:FF"))
        XCTAssertTrue(markdown.contains("## Decoded fields"))
    }

    func testAnonymizedReportReplacesEveryIdentifierConsistently() {
        let markdown = CombinedReportMarkdownExporter.markdown(for: report(), anonymize: true)
        XCTAssertFalse(markdown.contains("Acme-Office"))
        XCTAssertFalse(markdown.contains("AA:BB:CC:DD:EE:FF"))
        XCTAssertTrue(markdown.contains("Network 1"))
        XCTAssertTrue(markdown.contains("AP 1"))
        // The same AP keeps one label in the scan table, the finding and the
        // decoded-field row.
        XCTAssertFalse(markdown.contains("AP 2"))
    }

    func testTableCellsEscapePipesAndNewlines() {
        var report = report()
        report = CombinedReport(
            generatedAt: report.generatedAt, branding: nil, networkCount: 1,
            averageQuality: 1,
            scan: [
                CombinedReport.ScanRow(
                    ssid: "a|b\nc", alias: nil, bssid: "AA:BB:CC:DD:EE:FF", band: "5 GHz",
                    channel: 1, widthMHz: 20, signal: -60, quality: nil, security: "Open")
            ],
            survey: nil, findings: [], diagnostics: [], speedTests: [], events: [],
            reliability: nil)
        let markdown = CombinedReportMarkdownExporter.markdown(for: report)
        XCTAssertTrue(markdown.contains("a\\|b c"))
    }

    func testEmptyReportStillRendersHeadings() {
        let report = CombinedReport(
            generatedAt: Date(timeIntervalSince1970: 0), branding: nil, networkCount: 0,
            averageQuality: 0, scan: [], survey: nil, findings: [], diagnostics: [],
            speedTests: [], events: [], reliability: nil)
        let markdown = CombinedReportMarkdownExporter.markdown(for: report)
        XCTAssertTrue(markdown.contains("# LanFi combined report"))
        XCTAssertTrue(markdown.contains("No security findings in this scan."))
        XCTAssertTrue(markdown.hasSuffix("no telemetry.\n"))
    }
}
