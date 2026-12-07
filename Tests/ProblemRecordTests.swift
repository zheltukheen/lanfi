import Foundation
import LanFiCore
import XCTest

final class ProblemRecordTests: XCTestCase {
    private let base = Date(timeIntervalSince1970: 1_780_070_400)

    private func network(ssid: String, bssid: String, signal: Int = -60) -> NetworkModel {
        NetworkModel(
            summaryID: bssid, bssid: bssid, ssid: ssid, band: .band5, channel: 36,
            generation: .mode11ax, security: "WPA2", signal: signal)
    }

    private func snapshot() -> MonitorSnapshot {
        var snapshot = MonitorSnapshot()
        let home = network(ssid: "Home", bssid: "AA:AA:AA:AA:AA:AA")
        let cafe = network(ssid: "Cafe", bssid: "BB:BB:BB:BB:BB:BB")
        for minute in 0..<10 {
            snapshot.samples.append(
                MonitorSample(network: home, at: base.addingTimeInterval(Double(minute) * 60)))
        }
        snapshot.samples.append(MonitorSample(network: cafe, at: base.addingTimeInterval(600)))
        snapshot.events = [
            MonitorEvent(
                at: base.addingTimeInterval(120), kind: .disconnected, bssid: home.bssid,
                ssid: "Home", detail: ""),
            MonitorEvent(
                at: base.addingTimeInterval(420), kind: .disconnected, bssid: home.bssid,
                ssid: "Home", detail: ""),
            MonitorEvent(
                at: base.addingTimeInterval(300), kind: .disconnected, bssid: cafe.bssid,
                ssid: "Cafe", detail: ""),
            MonitorEvent(
                at: base.addingTimeInterval(60), kind: .connected, bssid: home.bssid,
                ssid: "Home", detail: ""),
        ]
        return snapshot
    }

    private func report(ssid: String, at date: Date) -> DiagnosticsReport {
        DiagnosticsReport(
            id: "report-\(ssid)", startedAt: date,
            finishedAt: date.addingTimeInterval(2),
            snapshot: LinkSnapshot(
                interfaceName: "en0", ssid: ssid, bssid: nil, powerOn: true,
                serviceActive: true, rssi: -60, noise: nil, snr: nil,
                transmitRateMbps: nil, channel: 36, band: "5 GHz", widthMHz: 80,
                security: "WPA2", ipv4Addresses: [], ipv6Addresses: [], router: nil,
                dnsServers: []),
            checks: [])
    }

    func testOnlyRepeatedSignalsBecomeRecords() {
        let records = ProblemRecordBuilder.records(from: snapshot())
        XCTAssertEqual(records.count, 1)
        XCTAssertEqual(records.first?.ssid, "Home")
        XCTAssertEqual(records.first?.signal, .disconnected)
        XCTAssertEqual(records.first?.count, 2)
    }

    func testARecordCarriesBothKindsOfEvidence() throws {
        let snapshot = snapshot()
        let reports = [report(ssid: "Home", at: base.addingTimeInterval(400))]
        let record = try XCTUnwrap(
            ProblemRecordBuilder.records(from: snapshot, reports: reports).first)
        XCTAssertEqual(record.eventIDs.count, 2)
        XCTAssertFalse(record.sampleIDs.isEmpty)
        XCTAssertEqual(record.diagnosticReportID, "report-Home")
        // Every id still points into the snapshot it came from.
        let eventIDs = Set(snapshot.events.map(\.id))
        let sampleIDs = Set(snapshot.samples.map(\.id))
        XCTAssertTrue(record.eventIDs.allSatisfy { eventIDs.contains($0) })
        XCTAssertTrue(record.sampleIDs.allSatisfy { sampleIDs.contains($0) })
    }

    func testAReportFromBeforeTheProblemIsNotEvidence() {
        let earlier = report(ssid: "Home", at: base.addingTimeInterval(-600))
        let record = ProblemRecordBuilder.records(from: snapshot(), reports: [earlier]).first
        XCTAssertNil(record?.diagnosticReportID)
    }

    func testAReportForAnotherNetworkIsNotAttached() {
        let other = report(ssid: "Cafe", at: base.addingTimeInterval(400))
        let record = ProblemRecordBuilder.records(from: snapshot(), reports: [other]).first
        XCTAssertNil(record?.diagnosticReportID)
    }

    func testRebuildKeepsTheRecordIdentityAndExtendsIt() throws {
        let snapshot = snapshot()
        let first = try XCTUnwrap(ProblemRecordBuilder.records(from: snapshot).first)
        var later = snapshot
        later.events.append(
            MonitorEvent(
                at: base.addingTimeInterval(900), kind: .disconnected,
                bssid: "AA:AA:AA:AA:AA:AA", ssid: "Home", detail: ""))
        let second = try XCTUnwrap(
            ProblemRecordBuilder.records(from: later, existing: [first]).first)
        XCTAssertEqual(second.id, first.id)
        XCTAssertEqual(second.count, 3)
        XCTAssertEqual(second.firstSeen, first.firstSeen)
        XCTAssertGreaterThan(second.lastSeen, first.lastSeen)
    }

    func testFollowUpCountsOnlyLaterSamplesAndEventsInsideTheWindow() {
        var later = snapshot()
        let after = base.addingTimeInterval(420)
        let home = network(ssid: "Home", bssid: "AA:AA:AA:AA:AA:AA", signal: -80)
        later.samples.append(MonitorSample(network: home, at: after.addingTimeInterval(300)))
        later.samples.append(MonitorSample(network: home, at: after.addingTimeInterval(600)))
        later.samples.append(
            MonitorSample(network: home, at: after.addingTimeInterval(7 * 3_600)))
        later.events.append(
            MonitorEvent(
                at: after.addingTimeInterval(120), kind: .disconnected,
                bssid: home.bssid, ssid: "Home", detail: ""))
        let record = ProblemRecordBuilder.records(from: snapshot()).first!

        let followUp = ProblemRecordBuilder.followUp(
            for: record, snapshot: later, now: after.addingTimeInterval(3_600))!
        // Minutes 8 and 9 of the original fixture are also after the record's
        // last sighting, plus the two added samples.
        XCTAssertEqual(followUp.sampleCount, 4)
        XCTAssertEqual(followUp.weakShare, 0.5)
        XCTAssertEqual(followUp.additionalEvents, 1)
        XCTAssertFalse(followUp.isComplete)

        let closed = ProblemRecordBuilder.followUp(
            for: record, snapshot: later, now: after.addingTimeInterval(7 * 3_600))!
        // The sample beyond the six-hour window never counts.
        XCTAssertEqual(closed.sampleCount, 4)
        XCTAssertTrue(closed.isComplete)
    }

    func testFollowUpIsPendingRightAfterTheRecord() {
        let record = ProblemRecordBuilder.records(from: snapshot()).first!
        XCTAssertNil(
            ProblemRecordBuilder.followUp(for: record, snapshot: snapshot(), now: record.lastSeen))
    }

    func testEverySignalNamesASurfaceToOpen() {
        XCTAssertEqual(ReliabilitySignal.disconnected.suggestedCheck, .diagnostics)
        XCTAssertEqual(ReliabilitySignal.weakSignal.suggestedCheck, .diagnostics)
        XCTAssertEqual(ReliabilitySignal.channelChanged.suggestedCheck, .toolkit)
        XCTAssertEqual(ReliabilitySignal.deauthBurst.suggestedCheck, .toolkit)
        XCTAssertEqual(ReliabilitySignal.vpnLeak.suggestedCheck, .toolkit)
    }

    func testStoreRoundTrip() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LanFiProblems-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ProblemRecordStore(directory: directory)
        let record = ProblemRecordBuilder.records(from: snapshot()).first!
        store.save([record])
        XCTAssertEqual(store.load(), [record])
        store.clear()
        XCTAssertTrue(store.load().isEmpty)
    }
}

@MainActor
final class ProblemRecordServiceTests: XCTestCase {
    func testAttachFillsTheReportOnAMatchingRecord() {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LanFiProblemsService-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let service = ProblemRecordService(store: ProblemRecordStore(directory: directory))
        let base = Date(timeIntervalSince1970: 1_780_070_400)
        let home = NetworkModel(
            summaryID: "AA", bssid: "AA:AA:AA:AA:AA:AA", ssid: "Home", band: .band5,
            channel: 36, generation: .mode11ax, security: "WPA2", signal: -60)
        var snapshot = MonitorSnapshot()
        snapshot.samples.append(MonitorSample(network: home, at: base))
        snapshot.samples.append(
            MonitorSample(network: home, at: base.addingTimeInterval(600)))
        snapshot.events = [
            MonitorEvent(
                at: base.addingTimeInterval(60), kind: .disconnected, bssid: home.bssid, ssid: "Home", detail: ""),
            MonitorEvent(
                at: base.addingTimeInterval(120), kind: .disconnected, bssid: home.bssid, ssid: "Home", detail: ""),
        ]
        service.rebuild(snapshot: snapshot, now: base)
        XCTAssertEqual(service.records.count, 1)
        let report = DiagnosticsReport(
            id: "r1", startedAt: base.addingTimeInterval(300),
            finishedAt: base.addingTimeInterval(302),
            snapshot: LinkSnapshot(
                interfaceName: "en0", ssid: "Home", bssid: nil, powerOn: true,
                serviceActive: true, rssi: -60, noise: nil, snr: nil,
                transmitRateMbps: nil, channel: 36, band: "5 GHz", widthMHz: 80,
                security: "WPA2", ipv4Addresses: [], ipv6Addresses: [], router: nil,
                dnsServers: []),
            checks: [])
        service.attach(report, now: base.addingTimeInterval(400))
        XCTAssertEqual(service.records.first?.diagnosticReportID, "r1")
    }
}
