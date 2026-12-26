import LanFiCore
import UserNotifications
import XCTest

final class SettingsContractTests: XCTestCase {
    func testUnknownStoredSectionFallsBackToGeneral() {
        XCTAssertEqual(SettingsContract.section(rawValue: nil), .general)
        XCTAssertEqual(SettingsContract.section(rawValue: "missing"), .general)
        for section in SettingsSection.allCases {
            XCTAssertEqual(SettingsContract.section(rawValue: section.rawValue), section)
        }
    }

    func testSavedAdapterMovesToTheSystemDefaultWhenItDisappears() {
        let available = ["en0", "en1"]
        let present = SettingsContract.scanInterfaceSelection(saved: "en1", available: available)
        XCTAssertEqual(present.selected, "en1")
        XCTAssertNil(present.savedUnavailable)
        XCTAssertFalse(present.usesSystemDefault)

        let missing = SettingsContract.scanInterfaceSelection(saved: "en9", available: available)
        XCTAssertEqual(missing.selected, "")
        XCTAssertEqual(missing.savedUnavailable, "en9")
        XCTAssertTrue(missing.usesSystemDefault)
        XCTAssertEqual(missing.options, available)

        let empty = SettingsContract.scanInterfaceSelection(saved: "  ", available: [])
        XCTAssertEqual(empty.selected, "")
        XCTAssertNil(empty.savedUnavailable)
        XCTAssertTrue(empty.usesSystemDefault)
    }

    func testRuleMoveChangesOrderAndIgnoresEdges() {
        let rules = ["a", "b", "c"]
        XCTAssertEqual(SettingsContract.moved(rules, from: 2, to: 0), ["c", "a", "b"])
        XCTAssertEqual(SettingsContract.moved(rules, from: 0, to: 1), ["b", "a", "c"])
        XCTAssertEqual(SettingsContract.moved(rules, from: 0, to: -1), rules)
        XCTAssertEqual(SettingsContract.moved(rules, from: 2, to: 3), rules)
        XCTAssertEqual(SettingsContract.moved(rules, from: 1, to: 1), rules)
    }

    func testReportScheduleSummaryCoversOffMissingFolderAndActive() {
        XCTAssertEqual(
            SettingsContract.reportScheduleSummary(enabled: false, minutes: 15, folder: "/tmp"),
            .off)
        XCTAssertEqual(
            SettingsContract.reportScheduleSummary(enabled: true, minutes: 15, folder: "  "),
            .missingFolder(minutes: 15))
        XCTAssertEqual(
            SettingsContract.reportScheduleSummary(enabled: true, minutes: 15, folder: "/tmp"),
            .active(minutes: 15))
        XCTAssertEqual(
            SettingsContract.reportScheduleSummary(enabled: true, minutes: 1, folder: "/tmp"),
            .active(minutes: 5))
    }

    func testNotificationConsentMapsSystemStatus() {
        XCTAssertEqual(NotificationConsent(.authorized), .allowed)
        XCTAssertEqual(NotificationConsent(.provisional), .allowed)
        XCTAssertEqual(NotificationConsent(.denied), .denied)
        XCTAssertEqual(NotificationConsent(.notDetermined), .undecided)
        XCTAssertTrue(NotificationConsent.allowed.isAllowed)
        XCTAssertFalse(NotificationConsent.denied.isAllowed)
        for consent in [NotificationConsent.undecided, .allowed, .denied] {
            XCTAssertFalse(consent.title.isEmpty)
        }
    }

    func testMenuBarReadingShowsDashWithoutAMeasurement() {
        XCTAssertEqual(MenuBarReading.text(bytesPerSecond: nil, unit: .bits), "—")
        XCTAssertEqual(MenuBarReading.rate(bytesPerSecond: nil, unit: .bytes), "—")
        let bits = MenuBarReading.text(bytesPerSecond: 1_000_000, unit: .bits)
        let bytes = MenuBarReading.text(bytesPerSecond: 1_000_000, unit: .bytes)
        XCTAssertNotEqual(bits, "—")
        XCTAssertNotEqual(bytes, "—")
        XCTAssertNotEqual(bits, bytes)
    }

    func testMenuBarReadingFreshness() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        XCTAssertTrue(MenuBarReading.isStale(lastSampleAt: nil, sampleInterval: 2, now: now))
        XCTAssertFalse(
            MenuBarReading.isStale(
                lastSampleAt: now.addingTimeInterval(-3), sampleInterval: 2, now: now))
        XCTAssertFalse(
            MenuBarReading.isStale(
                lastSampleAt: now.addingTimeInterval(-4), sampleInterval: 2, now: now))
        XCTAssertTrue(
            MenuBarReading.isStale(
                lastSampleAt: now.addingTimeInterval(-6), sampleInterval: 2, now: now))
        // The background sampler runs every 30 s, so a fresh 30 s reading stays fresh.
        XCTAssertFalse(
            MenuBarReading.isStale(
                lastSampleAt: now.addingTimeInterval(-30), sampleInterval: 30, now: now))
        // Even a fast sampler never marks a reading stale before five seconds.
        XCTAssertFalse(
            MenuBarReading.isStale(
                lastSampleAt: now.addingTimeInterval(-3), sampleInterval: 1, now: now))
        XCTAssertTrue(
            MenuBarReading.isStale(
                lastSampleAt: now.addingTimeInterval(-6), sampleInterval: 1, now: now))
    }

    func testSnapshotFileStateReportsWriteTimeAndSize() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LanFi-file-state-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }

        let missing = directory.appendingPathComponent("snapshot.json")
        XCTAssertEqual(SettingsContract.FileState.read(path: missing.path).exists, false)

        try Data("{\"networks\":[]}".utf8).write(to: missing)
        let state = SettingsContract.FileState.read(path: missing.path)
        XCTAssertTrue(state.exists)
        XCTAssertEqual(state.byteCount, 15)
        XCTAssertNotNil(state.modifiedAt)
    }

    func testRestoredPreferencesSurviveReopen() throws {
        let suite = "LanFi.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = AppSettingsStore(defaults: defaults)
        store.set(\.appearance, to: .dark)
        store.set(\.scanOnLaunch, to: false)
        store.set(\.networkInterface.preferred, to: "en1")

        let reopened = AppSettingsStore(defaults: defaults)
        XCTAssertEqual(reopened.settings.appearance, .dark)
        XCTAssertFalse(reopened.settings.scanOnLaunch)
        XCTAssertEqual(reopened.settings.networkInterface.preferred, "en1")

        reopened.set(\.appearance, to: .light)
        XCTAssertEqual(AppSettingsStore(defaults: defaults).settings.appearance, .light)
        XCTAssertEqual(
            defaults.string(forKey: AppSettingsKey.wifiInterface.rawValue), "en1")
    }
}
