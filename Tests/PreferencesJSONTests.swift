import LanFiCore
import XCTest

final class PreferencesJSONTests: XCTestCase {
    private struct Dated: Codable, Equatable {
        let when: Date
    }

    private func temporaryDefaults() throws -> (UserDefaults, String) {
        let suite = "LanFi.tests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        return (defaults, suite)
    }

    func testRoundTripAndClear() throws {
        let (defaults, suite) = try temporaryDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = PreferencesJSON<[Dated]>(.coloringRules, defaults: defaults)
        XCTAssertNil(store.load())

        let value = [Dated(when: Date(timeIntervalSince1970: 1_700_000_000))]
        store.save(value)
        XCTAssertEqual(store.load(), value)

        store.clear()
        XCTAssertNil(store.load())
    }

    func testCorruptValueReadsAsNothingSaved() throws {
        let (defaults, suite) = try temporaryDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        defaults.set(Data("not json".utf8), forKey: AppSettingsKey.coloringRules.rawValue)
        let store = PreferencesJSON<[Dated]>(.coloringRules, defaults: defaults)
        XCTAssertNil(store.load())
        // The fallback keeps a call site free of optionals without hiding the
        // corruption, because the next save overwrites the bad document.
        XCTAssertEqual(store.load(default: []), [])
    }

    func testMillisecondDatesAreWrittenAsWholeMilliseconds() throws {
        let (defaults, suite) = try temporaryDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = PreferencesJSON<Dated>(
            .columnProfiles, defaults: defaults, dates: .millisecondsSince1970)
        store.save(Dated(when: Date(timeIntervalSince1970: 1_700_000_000)))

        let data = try XCTUnwrap(defaults.data(forKey: AppSettingsKey.columnProfiles.rawValue))
        let object = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertEqual(object["when"] as? Double, 1_700_000_000_000)
        XCTAssertNotNil(store.load())
    }

    func testReferenceDateIsTheDefaultStrategy() throws {
        let (defaults, suite) = try temporaryDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        let store = PreferencesJSON<Dated>(.workspaceProfiles, defaults: defaults)
        store.save(Dated(when: Date(timeIntervalSince1970: 1_700_000_000)))

        let data = try XCTUnwrap(defaults.data(forKey: AppSettingsKey.workspaceProfiles.rawValue))
        let object = try XCTUnwrap(
            try JSONSerialization.jsonObject(with: data) as? [String: Any])
        // Foundation's reference date is 2001, so the raw number is not the
        // Unix time a millisecond store would write.
        XCTAssertNotEqual(object["when"] as? Double, 1_700_000_000)
        XCTAssertEqual(store.load()?.when, Date(timeIntervalSince1970: 1_700_000_000))
    }
}
