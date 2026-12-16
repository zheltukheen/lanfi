import XCTest
import LanFiCore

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

    func testReportCarriesTheLayeredPathVerdict() {
        var report = report()
        report.pathVerdict = CombinedReport.PathVerdict(
            owner: "The DNS resolver", firstFailure: "Name lookup",
            layers: [
                CombinedReport.PathVerdict.LayerRow(
                    layer: "Wi-Fi link", passed: true, detail: "Signal is -45 dBm."),
                CombinedReport.PathVerdict.LayerRow(
                    layer: "Name lookup", passed: false, detail: "The name lookup takes 250 ms."),
                CombinedReport.PathVerdict.LayerRow(
                    layer: "Server", passed: nil, detail: "The first byte was not measured."),
            ])
        let markdown = CombinedReportMarkdownExporter.markdown(for: report)
        XCTAssertTrue(markdown.contains("**Where the problem is:** The DNS resolver"))
        XCTAssertTrue(markdown.contains("First layer that failed: Name lookup"))
        XCTAssertTrue(markdown.contains("| Name lookup | Fail | The name lookup takes 250 ms. |"))
        XCTAssertTrue(markdown.contains("| Server | Not measured | The first byte was not measured. |"))

        let html = CombinedReportExporter.html(for: report)
        XCTAssertTrue(html.contains("Where the problem is:</strong> The DNS resolver"))
        XCTAssertTrue(html.contains("<td>Server</td><td class=\"meta\">Not measured</td>"))

        let anonymized = CombinedReportMarkdownExporter.markdown(for: report, anonymize: true)
        XCTAssertTrue(anonymized.contains("**Where the problem is:** The DNS resolver"))
        XCTAssertTrue(anonymized.contains("| Name lookup | Fail |"))
    }

    func testBuilderCopiesTheLayeredVerdictFromTheLatestRun() {
        let diagnostics = DemoData.diagnosticsReport()
        let built = CombinedReportBuilder.make(
            networks: [], analysis: .empty, survey: nil,
            diagnostics: diagnostics, speedTests: [], events: [])
        XCTAssertEqual(built.pathVerdict?.layers.count, PathLayer.allCases.count)
        XCTAssertEqual(built.pathVerdict?.owner, diagnostics.pathDiagnosis?.owner.title)
        XCTAssertEqual(
            built.pathVerdict?.firstFailure, diagnostics.pathDiagnosis?.firstFailure?.title)
        XCTAssertNotNil(built.pathVerdict?.firstFailure)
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

    /// G35 and G36: the handoff log and the drift rows are part of the same
    /// document as the scan, so a handover file tells what the Mac did and
    /// what a person changed on the AP.
    private func evidenceReport() -> CombinedReport {
        var report = report()
        report.handoff = CombinedReport.HandoffSummary(
            ssid: "Acme-Office", sampleCount: 12, observedSeconds: 240, pauseCount: 1,
            typicalRSSI: -74,
            steps: [
                CombinedReport.HandoffRow(
                    at: Date(timeIntervalSince1970: 1_800_000_200),
                    fromBSSID: "AA:BB:CC:DD:EE:FF", toBSSID: "AA:BB:CC:DD:EE:01",
                    rssiAtHandoff: -76, rssiAfter: -68, dwellSeconds: 95,
                    isWeakLanding: false, isDrop: false),
                CombinedReport.HandoffRow(
                    at: Date(timeIntervalSince1970: 1_800_000_300),
                    fromBSSID: "AA:BB:CC:DD:EE:01", toBSSID: "AA:BB:CC:DD:EE:02",
                    rssiAtHandoff: -70, rssiAfter: -84, dwellSeconds: 40,
                    isWeakLanding: true, isDrop: true),
            ])
        report.drift = CombinedReport.DriftSummary(
            baselineLabel: "Before the swap",
            baselineAt: Date(timeIntervalSince1970: 1_790_000_000),
            appearedCount: 1, disappearedCount: 0,
            rows: [
                CombinedReport.DriftRow(
                    field: "Security", ssid: "Acme-Office", bssid: "AA:BB:CC:DD:EE:FF",
                    from: "WPA3", to: "WPA2", isRegression: true),
                CombinedReport.DriftRow(
                    field: "Channel", ssid: "Acme-Office", bssid: "AA:BB:CC:DD:EE:01",
                    from: "36", to: "44", isRegression: false),
            ])
        return report
    }

    func testHandoffAndDriftSectionsReachMarkdownAndHTML() {
        let report = evidenceReport()
        let markdown = CombinedReportMarkdownExporter.markdown(for: report)
        XCTAssertTrue(markdown.contains("## Roaming journal — Acme-Office"))
        XCTAssertTrue(markdown.contains("Typical handoff at -74 dBm"))
        XCTAssertTrue(markdown.contains("landed weak · dropped 10 dB or more"))
        XCTAssertTrue(markdown.contains("## Configuration drift — Before the swap"))
        XCTAssertTrue(markdown.contains("| Security | Acme-Office | AA:BB:CC:DD:EE:FF | WPA3 | WPA2 | Regression |"))
        XCTAssertTrue(markdown.contains("| Channel | Acme-Office | AA:BB:CC:DD:EE:01 | 36 | 44 | Changed |"))

        let html = CombinedReportExporter.html(for: report)
        XCTAssertTrue(html.contains("Roaming journal — Acme-Office"))
        XCTAssertTrue(html.contains("Configuration drift — Before the swap"))
        XCTAssertTrue(html.contains("class=\"critical\">Regression"))
        XCTAssertTrue(html.contains("AA:BB:CC:DD:EE:02"))
    }

    /// An address that appears only in the handoff log or the drift table must
    /// still get a label, or the anonymized file would leak it.
    func testAnonymizerScrubsHandoffAndDriftAddresses() {
        let markdown = CombinedReportMarkdownExporter.markdown(
            for: evidenceReport(), anonymize: true)
        XCTAssertFalse(markdown.contains("AA:BB:CC:DD:EE:02"))
        XCTAssertFalse(markdown.contains("Acme-Office"))
        XCTAssertTrue(markdown.contains("## Roaming journal — Network 1"))
        XCTAssertTrue(markdown.contains("| Security | Network 1 | AP 1 | WPA3 | WPA2 | Regression |"))
        XCTAssertTrue(markdown.contains("AP 2"))
    }

    func testOptionsCanHideTheEvidenceSections() {
        var options = CombinedReportOptions.all
        options.handoff = false
        options.drift = false
        let markdown = CombinedReportMarkdownExporter.markdown(
            for: evidenceReport(), options: options)
        XCTAssertFalse(markdown.contains("## Roaming journal"))
        XCTAssertFalse(markdown.contains("## Configuration drift"))
        XCTAssertEqual(CombinedReportOptions.all.enabledCount, 11)
    }

    func testSummariesCopyTheMeasuredValues() {
        let log = CorridorHandoffLog(
            ssid: "Office",
            steps: [
                HandoffStep(
                    index: 0, at: Date(timeIntervalSince1970: 10),
                    fromBSSID: "AA", toBSSID: "BB", rssiAtHandoff: -80, rssiAfter: -79,
                    dwellSeconds: 30, gapSeconds: nil)
            ],
            sampleCount: 4, observedSeconds: 120, pauseCount: 0)
        let handoff = try? XCTUnwrap(CombinedReport.HandoffSummary.make(log))
        XCTAssertEqual(handoff?.ssid, "Office")
        XCTAssertEqual(handoff?.typicalRSSI, -80)
        XCTAssertEqual(handoff?.steps.first?.rssiAfter, -79)
        XCTAssertNil(
            CombinedReport.HandoffSummary.make(
                CorridorHandoffLog(
                    ssid: "", steps: [], sampleCount: 0, observedSeconds: 0, pauseCount: 0)))
    }

    /// The CLI builds the same document from a saved scan, and it claims no
    /// survey, monitor history or speed test that the file cannot carry.
    func testScanExportReportKeepsOnlyWhatTheFileCarries() {
        let export = ScanExport(
            networks: [
                makeNetwork(
                    bssid: "AA:BB:CC:DD:EE:09", ssid: "Cafe", security: "Open",
                    signal: -58)
            ])
        let report = export.combinedReport(generatedAt: Date(timeIntervalSince1970: 0))
        XCTAssertEqual(report.networkCount, 1)
        XCTAssertNil(report.survey)
        XCTAssertNil(report.reliability)
        XCTAssertNil(report.handoff)
        XCTAssertNil(report.drift)
        XCTAssertTrue(report.events.isEmpty)

        let markdown = CombinedReportMarkdownExporter.markdown(for: report)
        XCTAssertTrue(markdown.contains("| Cafe |"))
        XCTAssertFalse(markdown.contains("## Survey"))
        XCTAssertFalse(markdown.contains("## Roaming journal"))

        let anonymized = CombinedReportMarkdownExporter.markdown(for: report, anonymize: true)
        XCTAssertFalse(anonymized.contains("Cafe"))
        XCTAssertFalse(anonymized.contains("AA:BB:CC:DD:EE:09"))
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
