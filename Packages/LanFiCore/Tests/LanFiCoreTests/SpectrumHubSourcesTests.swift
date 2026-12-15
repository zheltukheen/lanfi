import XCTest
@testable import LanFiCore

final class SpectrumHubSourcesTests: XCTestCase {
    func testEveryKindIsListedInAStableOrder() {
        let sources = SpectrumHub.sources(rfExplorerPorts: [], wispyNames: [], zigbeeAdapters: [])
        XCTAssertEqual(sources.map(\.kind), SpectrumSourceKind.allCases)
    }

    func testWithoutHardwareOnlyTheImportedSourcesAreReady() {
        let sources = SpectrumHub.sources(rfExplorerPorts: [], wispyNames: [], zigbeeAdapters: [])
        XCTAssertEqual(sources.first { $0.kind == .rfExplorer }?.state, .absent)
        XCTAssertEqual(sources.first { $0.kind == .wispy }?.state, .absent)
        XCTAssertEqual(sources.first { $0.kind == .zigbee }?.state, .absent)
        XCTAssertEqual(sources.first { $0.kind == .csvTrace }?.state, .importOnly)
        XCTAssertEqual(sources.filter(\.isReady).map(\.kind), [.remoteSensor, .csvTrace])
    }

    func testAttachedHardwareIsReportedPerSource() {
        let adapter = ZigbeeAdapter(
            path: "/dev/cu.usbserial-1420", stackVersion: "3.3.0",
            ieeeAddress: "00:12:4B:00:1C:2D:3E:4F")
        let sources = SpectrumHub.sources(
            rfExplorerPorts: ["/dev/cu.usbserial-0001"],
            wispyNames: ["Wi-Spy DBx"],
            zigbeeAdapters: [adapter]
        )
        XCTAssertEqual(
            sources.first { $0.kind == .rfExplorer }?.state,
            .live(ports: ["/dev/cu.usbserial-0001"]))
        XCTAssertEqual(sources.first { $0.kind == .wispy }?.state, .detected(names: ["Wi-Spy DBx"]))
        XCTAssertEqual(sources.first { $0.kind == .zigbee }?.state, .adapter(adapter))
        XCTAssertTrue(sources.allSatisfy(\.isReady))
    }

    func testFirstAdapterNamesTheZigbeeRow() {
        let first = ZigbeeAdapter(path: "/dev/cu.usbmodem1", stackVersion: "3.4.0", ieeeAddress: nil)
        let second = ZigbeeAdapter(path: "/dev/cu.usbmodem2", stackVersion: "3.4.0", ieeeAddress: nil)
        let sources = SpectrumHub.sources(
            rfExplorerPorts: [], wispyNames: [], zigbeeAdapters: [first, second])
        XCTAssertEqual(sources.first { $0.kind == .zigbee }?.state, .adapter(first))
    }
}
