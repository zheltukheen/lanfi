import XCTest
import LanFiCore

final class RoamingAnalyzerTests: XCTestCase {
    private func sample(_ bssid: String, rssi: Int, at seconds: TimeInterval) -> MonitorSample {
        let network = makeNetwork(bssid: bssid, band: .band5, channel: 44, signal: rssi)
        return MonitorSample(network: network, at: Date(timeIntervalSince1970: seconds))
    }

    @MainActor
    func testFrozenWalkAndExportUseOnlyTheSelectedWindow() throws {
        let session = RoamingTestSession()
        let start = Date(timeIntervalSince1970: 100)
        let readings = [
            sample("before", rssi: -65, at: 99),
            sample("first", rssi: -60, at: 100),
            sample("second", rssi: -55, at: 103),
            sample("after", rssi: -50, at: 106),
        ]
        session.startWalk(at: start)
        let id = session.walkID
        session.startWalk(at: start.addingTimeInterval(1))
        XCTAssertEqual(session.walkID, id)
        session.finish(samples: readings, events: [], connected: nil, visible: [], at: start.addingTimeInterval(5))
        let frozen = try XCTUnwrap(session.frozen)
        XCTAssertEqual(frozen.samples.map(\.bssid), ["first", "second"])
        let text = session.reportText(samples: frozen.samples, assessment: nil)
        XCTAssertTrue(text.contains("first → second"))
        XCTAssertFalse(text.contains("before"))
        XCTAssertFalse(text.contains("after"))
        XCTAssertTrue(text.hasSuffix("—  —"))
        session.useAllHistory()
        XCTAssertNil(session.frozen)
        XCTAssertEqual(session.window(readings, at: \.at), readings)
    }

    func testCapabilityBitsComeFromInformationElements() {
        let network = makeNetwork(
            informationElements: [
                InformationElement(
                    id: "70", elementId: 70, length: 5, name: "RM Enabled Capabilities",
                    summary: "", detailLines: [], rawHex: ""),
                InformationElement(
                    id: "54", elementId: 54, length: 3, name: "Mobility Domain",
                    summary: "", detailLines: [], rawHex: ""),
            ])
        let capabilities = RoamingAnalyzer.capabilities(for: network)
        XCTAssertTrue(capabilities.radioMeasurements)
        XCTAssertTrue(capabilities.bssTransition)
        XCTAssertFalse(capabilities.fastTransition)
        XCTAssertEqual(capabilities.supportedCount, 2)
    }

    func testTransitionsFollowBSSIDChangesInTimeOrder() {
        let samples = [
            sample("AA:00:00:00:00:01", rssi: -72, at: 1),
            sample("AA:00:00:00:00:01", rssi: -70, at: 0),
            sample("AA:00:00:00:00:02", rssi: -55, at: 2),
        ]
        let transitions = RoamingAnalyzer.transitions(from: samples)
        XCTAssertEqual(transitions.count, 1)
        XCTAssertEqual(transitions[0].fromBSSID, "AA:00:00:00:00:01")
        XCTAssertEqual(transitions[0].toBSSID, "AA:00:00:00:00:02")
        XCTAssertEqual(transitions[0].strengthDelta, 17)
        XCTAssertFalse(transitions[0].isFailure)
    }

    func testFailedRoamIsDetected() {
        let samples = [
            sample("AA:00:00:00:00:01", rssi: -50, at: 0),
            sample("AA:00:00:00:00:02", rssi: -82, at: 60),
        ]
        XCTAssertEqual(RoamingAnalyzer.transitions(from: samples).first?.isFailure, true)
    }

    func testWeakConnectedClientWithStrongerSiblingIsSticky() {
        let connected = makeNetwork(
            bssid: "AA:00:00:00:00:01", band: .band5, channel: 44, signal: -78)
        let better = makeNetwork(
            bssid: "AA:00:00:00:00:02", band: .band5, channel: 44, signal: -60)
        let verdicts = RoamingAnalyzer.verdicts(connected: connected, visible: [connected, better])
        XCTAssertEqual(verdicts.map(\.kind), [.sticky])
    }

    func testStrongConnectedClientHasNoVerdicts() {
        let connected = makeNetwork(bssid: "AA:00:00:00:00:01", signal: -52)
        XCTAssertTrue(RoamingAnalyzer.verdicts(connected: connected, visible: [connected]).isEmpty)
    }

    func testBandSteeringOpportunityOn24GHz() {
        let connected = makeNetwork(
            bssid: "AA:00:00:00:00:01", band: .band24, channel: 6, signal: -60)
        let five = makeNetwork(bssid: "AA:00:00:00:00:02", band: .band5, channel: 44, signal: -50)
        let verdicts = RoamingAnalyzer.verdicts(connected: connected, visible: [connected, five])
        XCTAssertEqual(verdicts.map(\.kind), [.bandSteering])
    }

    func testAssessmentWithoutConnectedNetworkIsNil() {
        XCTAssertNil(RoamingAnalyzer.assess(connected: nil, visible: [], samples: []))
    }
}

final class LinkTelemetryTests: XCTestCase {
    func testSummaryOfRates() {
        let start = Date(timeIntervalSince1970: 0)
        let samples = [
            LinkRateSample(at: start, rateMbps: 300),
            LinkRateSample(at: start.addingTimeInterval(5), rateMbps: 900),
            LinkRateSample(at: start.addingTimeInterval(10), rateMbps: 600),
        ]
        let summary = LinkTelemetrySummary.make(samples: samples)
        XCTAssertEqual(summary.sampleCount, 3)
        XCTAssertEqual(summary.rateMin, 300)
        XCTAssertEqual(summary.rateMax, 900)
        XCTAssertEqual(summary.rateAverage ?? 0, 600, accuracy: 0.001)
        XCTAssertEqual(summary.latest?.rateMbps, 600)
    }

    func testEmptySummary() {
        XCTAssertEqual(LinkTelemetrySummary.make(samples: []), .empty)
        XCTAssertEqual(LinkTelemetryPresentation.rate(nil), "—")
    }

    func testLinkTelemetryRequiresTheSameKnownAccessPoint() {
        let selected = "AA:BB:CC:11:22:33"
        XCTAssertTrue(LinkTelemetryPresentation.matches(selected, connectedTo: selected.lowercased()))
        XCTAssertFalse(LinkTelemetryPresentation.matches(selected, connectedTo: "AA:BB:CC:11:22:34"))
        XCTAssertFalse(LinkTelemetryPresentation.matches(selected, connectedTo: nil))
        XCTAssertFalse(LinkTelemetryPresentation.matches("", connectedTo: ""))
    }

    func testNSSIsLabelledAsCapability() {
        XCTAssertEqual(LinkTelemetryPresentation.nssCapability(streams: 1), "1 stream (capability)")
        XCTAssertEqual(LinkTelemetryPresentation.nssCapability(streams: 4), "4 streams (capability)")
        XCTAssertEqual(LinkTelemetryPresentation.nssCapability(streams: nil), "—")
    }
}

final class KnownNetworkTests: XCTestCase {
    func testParserDropsHeaderBlankLinesAndIndentation() {
        let output = """
            Preferred networks on en0:
            \tHomeNet
            Office-5G

            Guest
            """
        XCTAssertEqual(KnownNetworksParser.parse(output), ["HomeNet", "Office-5G", "Guest"])
    }

    func testQRPayloadEscapesSpecials() {
        XCTAssertEqual(
            WiFiQRPayload.string(ssid: "Cafe;Guest", password: "p:a,ss\"word", security: .wpa),
            #"WIFI:T:WPA;S:Cafe\;Guest;P:p\:a\,ss\"word;;"#)
    }

    func testOpenNetworkOmitsPassword() {
        XCTAssertEqual(
            WiFiQRPayload.string(ssid: "Lobby", password: "ignored", security: .open),
            "WIFI:T:nopass;S:Lobby;;")
    }
}

final class CombinedReportTests: XCTestCase {
    func testSurveyReportFlagsLegacySamples() {
        var project = SurveyProject.new(name: "Legacy")
        project.samples = [
            SurveySample(
                id: UUID(), x: 0.2, y: 0.2, rssi: -52, ssid: "Printer",
                bssid: "AA:00:00:00:00:09", recordedAt: Date(), legacyOnly: true),
            SurveySample(
                id: UUID(), x: 0.4, y: 0.4, rssi: -58, ssid: "Office",
                bssid: "AA:00:00:00:00:0A", recordedAt: Date(), legacyOnly: false),
        ]
        let report = CombinedReportBuilder.make(
            networks: [], analysis: .empty, survey: project, diagnostics: nil,
            speedTests: [], events: [])
        XCTAssertEqual(report.survey?.legacySampleCount, 1)
        let html = CombinedReportExporter.html(for: report)
        XCTAssertTrue(html.contains("802.11b-only"))
    }

    func testReportCarriesDecodedFields() {
        let network = makeNetwork(
            bssid: "AA:BB:CC:DD:EE:02", ssid: "Lab", channel: 36, signal: -61)
        let report = CombinedReportBuilder.make(
            networks: [network], analysis: .empty, survey: nil, diagnostics: nil,
            speedTests: [], events: [])
        XCTAssertFalse(report.decodedFields.isEmpty)
        XCTAssertTrue(report.decodedFields.contains { $0.key == "radio.frequency" })
        let html = CombinedReportExporter.html(for: report)
        XCTAssertTrue(html.contains("Decoded fields"))
        XCTAssertTrue(html.contains("radio.frequency"))
    }

    func testBuilderIncludesScanFindingsAndEscapesHTML() {
        let network = makeNetwork(
            bssid: "AA:BB:CC:DD:EE:01", ssid: "Cafe <Guest>", security: "Open", signal: -58)
        let report = CombinedReportBuilder.make(
            generatedAt: Date(timeIntervalSince1970: 0),
            networks: [network],
            analysis: .empty,
            survey: nil,
            diagnostics: nil,
            speedTests: [],
            events: []
        )
        XCTAssertEqual(report.networkCount, 1)
        XCTAssertEqual(report.scan.first?.ssid, "Cafe <Guest>")

        let html = CombinedReportExporter.html(for: report)
        XCTAssertTrue(html.contains("Cafe &lt;Guest&gt;"))
        XCTAssertFalse(html.contains("Cafe <Guest>"))
        XCTAssertTrue(html.contains("LanFi combined report"))
        XCTAssertTrue(html.contains("Scan"))
    }

    func testBrandingComesFromTheSurveyReportSettings() {
        var project = SurveyProject.new(name: "HQ")
        project.reportTitle = "Acme <HQ> survey"
        project.clientName = "Acme & Co"
        project.reportNotes = "Second floor\nNext visit in Q1"
        let report = CombinedReportBuilder.make(
            networks: [], analysis: .empty, survey: project, diagnostics: nil,
            speedTests: [], events: [])
        XCTAssertEqual(report.branding?.title, "Acme <HQ> survey")
        XCTAssertEqual(report.branding?.clientName, "Acme & Co")
        let html = CombinedReportExporter.html(for: report)
        XCTAssertTrue(html.contains("Acme &lt;HQ&gt; survey"))
        XCTAssertTrue(html.contains("Prepared for Acme &amp; Co"))
        XCTAssertTrue(html.contains("Second floor<br>Next visit in Q1"))
        XCTAssertFalse(html.contains("LanFi combined report"))
    }

    func testEscapeHandlesAmpersandsAndQuotes() {
        XCTAssertEqual(CombinedReportExporter.escape("a&b <c> \"d\""), "a&amp;b &lt;c&gt; &quot;d&quot;")
    }

    func testReportListsPlacedAccessPointsAsClickableRows() {
        var project = SurveyProject.new(name: "Office")
        project.accessPoints = [
            SurveyAccessPoint.new(
                x: 0.25, y: 0.5, band: "5GHz", channel: 44, name: "Lobby"),
            SurveyAccessPoint.new(
                x: 0.75, y: 0.25, band: "6GHz", channel: 37, txPowerDbm: 18,
                pattern: .panel, headingDegrees: 90),
        ]
        let report = CombinedReportBuilder.make(
            networks: [], analysis: .empty, survey: project, diagnostics: nil,
            speedTests: [], events: [])

        XCTAssertEqual(report.survey?.accessPoints.count, 2)
        XCTAssertEqual(report.survey?.accessPoints.last?.channel, 37)
        XCTAssertEqual(report.survey?.accessPoints.last?.pattern, "panel")

        let html = CombinedReportExporter.html(for: report)
        XCTAssertTrue(html.contains("<details class=\"ap\">"))
        XCTAssertTrue(html.contains("AP 2"))
        XCTAssertTrue(html.contains("ch 37"))
        XCTAssertTrue(html.contains("Panel 60°"))
        XCTAssertTrue(html.contains("placed at 75% across, 25% down the plan"))
        XCTAssertTrue(html.contains("<strong>Lobby</strong>"))

        let empty = CombinedReportBuilder.make(
            networks: [], analysis: .empty, survey: SurveyProject.new(name: "Empty"),
            diagnostics: nil, speedTests: [], events: [])
        XCTAssertFalse(CombinedReportExporter.html(for: empty).contains("Access points"))
    }

    func testReportCarriesAliasesAndBSSIDsInTheScanTable() {
        let network = makeNetwork(
            bssid: "AA:BB:CC:DD:EE:07", ssid: "Lab", signal: -50)
        var annotation = NetworkAnnotation()
        annotation.alias = "Office AP"
        let report = CombinedReportBuilder.make(
            networks: [network], analysis: .empty, survey: nil, diagnostics: nil,
            speedTests: [], events: [], annotations: [network.id: annotation])

        XCTAssertEqual(report.scan.first?.alias, "Office AP")
        XCTAssertEqual(report.scan.first?.bssid, "AA:BB:CC:DD:EE:07")
        let html = CombinedReportExporter.html(for: report)
        XCTAssertTrue(html.contains("<th>Alias</th>"))
        XCTAssertTrue(html.contains("Office AP"))
        XCTAssertTrue(html.contains("AA:BB:CC:DD:EE:07"))
    }

    func testSpeedRowsKeepNewestLast() {
        let old = ThroughputMeasurement(
            report: ThroughputReport(
                downloadMbps: 100, uploadMbps: 20, latencyMilliseconds: 12,
                responsiveness: nil, testedAt: Date(timeIntervalSince1970: 10)))
        let new = ThroughputMeasurement(
            report: ThroughputReport(
                downloadMbps: 200, uploadMbps: 30, latencyMilliseconds: 9,
                responsiveness: nil, testedAt: Date(timeIntervalSince1970: 20)))
        let report = CombinedReportBuilder.make(
            networks: [], analysis: .empty, survey: nil, diagnostics: nil,
            speedTests: [old, new], events: [])
        XCTAssertEqual(report.speedTests.count, 2)
        XCTAssertEqual(report.speedTests.first?.downloadMbps, 100)
        XCTAssertTrue(CombinedReportExporter.html(for: report).contains("200"))
    }
}
