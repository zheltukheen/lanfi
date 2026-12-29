import XCTest
import LanFiCore

final class WorkspaceLayoutE14Tests: XCTestCase {
    func testInspectorKeepsTableMinimumAtMinimumWindow() {
        let width = WorkspaceLayout.inspectorWidth(
            preferred: 500, containerWidth: 900, showInspector: true)
        XCTAssertEqual(width, 500)
        XCTAssertGreaterThanOrEqual(900 - width, WorkspaceLayout.minTableWidth)

        let narrow = WorkspaceLayout.inspectorWidth(
            preferred: 500, containerWidth: 700, showInspector: true)
        XCTAssertEqual(narrow, 420)
        XCTAssertEqual(700 - narrow, WorkspaceLayout.minTableWidth)

        let tiny = WorkspaceLayout.inspectorWidth(
            preferred: 500, containerWidth: 320, showInspector: true)
        XCTAssertEqual(tiny, 40)
        XCTAssertEqual(320 - tiny, WorkspaceLayout.minTableWidth)
    }

    func testInspectorClampsPreferredSizeAndCanHide() {
        XCTAssertEqual(
            WorkspaceLayout.inspectorWidth(preferred: 120, containerWidth: 900, showInspector: true),
            WorkspaceLayout.minInspectorWidth)
        XCTAssertEqual(
            WorkspaceLayout.inspectorWidth(preferred: 400, containerWidth: 1200, showInspector: true), 400)
        XCTAssertEqual(
            WorkspaceLayout.inspectorWidth(preferred: 400, containerWidth: 900, showInspector: false), 0)
    }

    func testBottomPanelKeepsTableVisibleAndHasWorkspace() {
        XCTAssertEqual(
            WorkspaceLayout.bottomPanelHeight(preferred: 460, containerHeight: 800), 460)
        XCTAssertEqual(
            WorkspaceLayout.bottomPanelHeight(preferred: 600, containerHeight: 800), 600)
        let constrained = WorkspaceLayout.bottomPanelHeight(preferred: 600, containerHeight: 500)
        XCTAssertEqual(constrained, 320)
        XCTAssertEqual(500 - constrained, WorkspaceLayout.minTableHeight)

        let tiny = WorkspaceLayout.bottomPanelHeight(preferred: 600, containerHeight: 220)
        XCTAssertEqual(tiny, 40)
        XCTAssertEqual(220 - tiny, WorkspaceLayout.minTableHeight)

        let normal = WorkspaceLayout.bottomPanelHeight(preferred: 460, containerHeight: 640)
        XCTAssertLessThanOrEqual(normal, 640 - WorkspaceLayout.minTableHeight)
        XCTAssertGreaterThanOrEqual(
            normal - WorkspaceLayout.panelChromeHeight, WorkspaceLayout.minPanelWorkspaceHeight)
    }

    func testRestoredSizeIsClampedToCurrentGeometry() {
        let restoredPanel = WorkspaceLayout.bottomPanelHeight(preferred: 900, containerHeight: 620)
        XCTAssertEqual(restoredPanel, 440)
        let restoredInspector = WorkspaceLayout.inspectorWidth(
            preferred: 900, containerWidth: 720, showInspector: true)
        XCTAssertEqual(restoredInspector, 440)
    }
}

final class InspectorValuePresentationE14Tests: XCTestCase {
    func testUnknownCapabilitiesAreNotReportedAsNo() {
        let network = makeNetwork()
        XCTAssertEqual(InspectorValuePresentation.fastTransition(nil), InspectorValuePresentation.unknown)
        XCTAssertEqual(InspectorValuePresentation.fastTransition(true), String(localized: "Yes"))
        XCTAssertEqual(InspectorValuePresentation.fastTransition(false), String(localized: "No"))
        XCTAssertEqual(InspectorValuePresentation.country(nil), InspectorValuePresentation.unknown)
        XCTAssertEqual(InspectorValuePresentation.country("  "), InspectorValuePresentation.unknown)
        XCTAssertEqual(InspectorValuePresentation.country("US"), "US")
        XCTAssertEqual(InspectorValuePresentation.channelWidth(network), InspectorValuePresentation.unknown)
        XCTAssertEqual(InspectorValuePresentation.maxRate(network), InspectorValuePresentation.unknown)
        XCTAssertEqual(InspectorValuePresentation.streams(network), InspectorValuePresentation.unknown)
        XCTAssertEqual(
            InspectorValuePresentation.protectionMode(network), InspectorValuePresentation.unknown)
    }

    func testMeasuredValuesStayDistinct() {
        let network = makeNetwork(channelWidthMHz: 80, maxRate: 1200, streams: 4, protectionMode: "RTS/CTS")
        XCTAssertEqual(InspectorValuePresentation.channelWidth(network), "80 MHz")
        XCTAssertEqual(InspectorValuePresentation.maxRate(network), "1200 Mbit/s")
        XCTAssertEqual(InspectorValuePresentation.streams(network), "4")
        XCTAssertEqual(InspectorValuePresentation.protectionMode(network), "RTS/CTS")
    }
}

final class RawDataPresentationE14Tests: XCTestCase {
    private func element(
        _ id: String, elementId: Int, length: Int, name: String, summary: String,
        detail: [String] = [], rawHex: String
    ) -> InformationElement {
        InformationElement(
            id: id, elementId: elementId, length: length, name: name, summary: summary,
            detailLines: detail, rawHex: rawHex)
    }

    func testRowsPairRepeatedElementsWithDecodedOccurrences() {
        let network = makeNetwork(informationElements: [
            element(
                "a", elementId: 221, length: 5, name: "Vendor Specific",
                summary: "Vendor: First", rawHex: "AA BB CC DD EE"),
            element(
                "b", elementId: 221, length: 6, name: "Vendor Specific",
                summary: "Vendor: Second", rawHex: "11 22 33 44 55 66"),
            element(
                "unknown", elementId: 250, length: 2, name: "Unknown IE 250",
                summary: "Unparsed", rawHex: "DE AD"),
        ])
        let rows = RawDataPresentation.rows(for: network)
        XCTAssertEqual(rows.map(\.id), ["a", "b", "unknown"])
        XCTAssertEqual(rows[0].decodedKey, "ie.element.221.0")
        XCTAssertEqual(rows[0].decodedValue, "Vendor: First")
        XCTAssertEqual(rows[1].decodedKey, "ie.element.221.1")
        XCTAssertEqual(rows[1].decodedValue, "Vendor: Second")
        XCTAssertEqual(rows[2].decodedKey, "ie.element.250.0")
        XCTAssertEqual(rows[2].decodedValue, "Unparsed")
        XCTAssertEqual(rows[1].element.rawHex, "11 22 33 44 55 66")
    }

    func testEmptyRawDataProducesNoRowsAndHeaderOnlyCSV() {
        let network = makeNetwork(informationElements: [])
        XCTAssertTrue(RawDataPresentation.rows(for: network).isEmpty)
        let csv = RawDataPresentation.exportCSV(for: network)
        XCTAssertTrue(csv.contains("\"Element ID\""))
        XCTAssertEqual(csv.components(separatedBy: "\r\n").filter { !$0.isEmpty }.count, 1)
    }

    func testExportKeepsUnknownElementsAndFullLongHex() {
        let longHex = (0..<2048).map { String(format: "%02X", $0 % 256) }.joined(separator: " ")
        let network = makeNetwork(informationElements: [
            element(
                "unknown", elementId: 250, length: 2048, name: "Unknown IE 250",
                summary: "Unparsed payload", detail: ["Payload: 2048 bytes"], rawHex: longHex),
            element(
                "damaged", elementId: 1, length: 0, name: "Truncated IE",
                summary: "Malformed: truncated element", rawHex: "01"),
        ])
        let rows = RawDataPresentation.rows(for: network)
        XCTAssertEqual(rows.count, 2)
        XCTAssertEqual(rows[1].element.elementId, 1)
        let csv = RawDataPresentation.exportCSV(for: network)
        XCTAssertTrue(csv.contains(longHex))
        XCTAssertTrue(csv.contains("Malformed: truncated element"))
        XCTAssertTrue(csv.contains("\"ie.element.250.0\""))
        let copy = RawDataPresentation.copyText(for: network)
        XCTAssertTrue(copy.contains(longHex))
        XCTAssertTrue(copy.contains("Raw: 01"))
    }
}

private func makeNetwork(
    channelWidthMHz: Int = 0,
    maxRate: Double? = nil,
    streams: Int? = nil,
    protectionMode: String? = nil,
    informationElements: [InformationElement] = []
) -> NetworkModel {
    NetworkModel(
        id: "net", bssid: "AA:BB:CC:DD:EE:01", ssid: "Lab", band: .band5, channel: 36,
        channelWidthMHz: channelWidthMHz, generation: .unknown, security: "WPA2 Personal",
        vendor: "Test", apName: nil, mode: "Infrastructure", signal: -60, noise: nil, snr: nil,
        basicRates: nil, minBasicRate: nil, maxBasicRate: nil, minRate: nil, maxRate: maxRate,
        centerFrequency: nil, channelUtilization: nil, beaconInterval: nil, beaconRate: nil,
        beaconAirtime: nil, beaconMode: nil, countryCode: nil, fastTransition: nil,
        protectionMode: protectionMode, stations: nil, clients: nil, streams: streams, type: nil,
        wps: nil, wpsEnabled: nil, pmfRequired: nil, ieCount: nil, ieTotalLength: nil,
        ratesEstimated: false, informationElements: informationElements, count: 1,
        firstSeen: Date(timeIntervalSince1970: 0), lastSeen: Date(timeIntervalSince1970: 0))
}
