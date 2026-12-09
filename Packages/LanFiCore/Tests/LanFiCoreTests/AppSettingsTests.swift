import XCTest
@testable import LanFiCore

final class AppSettingsTests: XCTestCase {
    private var suiteName = ""
    private var defaults: UserDefaults!

    override func setUp() {
        super.setUp()
        suiteName = "LanFiCoreTests.\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suiteName)
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suiteName)
        defaults = nil
        super.tearDown()
    }

    func testDefaults() {
        let store = AppSettingsStore(defaults: defaults)
        XCTAssertEqual(store.settings.appearance, .system)
        XCTAssertEqual(store.settings.rowDensity, 30)
        XCTAssertTrue(store.settings.toolbarSearch)
        XCTAssertTrue(store.settings.scanOnLaunch)
        XCTAssertEqual(store.settings.refreshInterval, 3)
    }

    func testMigratesLegacyKeys() {
        defaults.set("dark", forKey: "LanFi.appearance")
        defaults.set(38.0, forKey: "LanFi.rowDensity")
        defaults.set(true, forKey: "LanFi.highContrast")
        defaults.set(false, forKey: "LanFi.graph.channel")
        defaults.set(10.0, forKey: "RefreshIntervalSeconds")

        let store = AppSettingsStore(defaults: defaults)
        XCTAssertEqual(store.settings.appearance, .dark)
        XCTAssertEqual(store.settings.rowDensity, 38)
        XCTAssertTrue(store.settings.highContrast)
        XCTAssertFalse(store.settings.showChannelRecommendations)
        XCTAssertEqual(store.settings.refreshInterval, 10)
    }

    func testSaveWritesLegacyKeysAndReloads() {
        let store = AppSettingsStore(defaults: defaults)
        var settings = store.settings
        settings.appearance = .light
        settings.highContrast = true
        settings.refreshInterval = 5
        store.save(settings)

        XCTAssertEqual(defaults.string(forKey: "LanFi.appearance"), "light")
        XCTAssertTrue(defaults.bool(forKey: "LanFi.highContrast"))
        XCTAssertEqual(defaults.double(forKey: "RefreshIntervalSeconds"), 5)

        let reloaded = AppSettingsStore(defaults: defaults)
        XCTAssertEqual(reloaded.settings, settings)
    }

    func testHeatmapRangeRoundTripsAndDropsInvalidEntries() {
        let store = AppSettingsStore(defaults: defaults)
        var settings = store.settings
        settings.survey.heatmapRanges = [
            "signal": .init(lower: -80, upper: -50),
            "latency": .init(lower: 400, upper: 100),
        ]
        store.save(settings)

        let reloaded = AppSettingsStore(defaults: defaults)
        XCTAssertEqual(
            reloaded.settings.survey.heatmapRanges["signal"],
            .init(lower: -80, upper: -50))
        XCTAssertNil(reloaded.settings.survey.heatmapRanges["latency"])
    }

    func testBandScopeFallsBackToAll() {
        defaults.set("nonsense", forKey: "LanFi.survey.heatmapBandScope")
        XCTAssertEqual(
            AppSettingsStore(defaults: defaults).settings.survey.heatmapBandScope, "all")
    }

    func testSettingsWithoutHeatmapControlsStillDecode() throws {
        // A 5.11.0 blob has a survey section with only heatmapDetail; the new
        // controls must default instead of failing the whole settings record.
        var settings = AppSettings()
        settings.appearance = .dark
        settings.survey.heatmapDetail = .high
        var object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(settings))
        if var dictionary = object as? [String: Any],
            var survey = dictionary["survey"] as? [String: Any]
        {
            survey.removeValue(forKey: "heatmapOpacity")
            survey.removeValue(forKey: "showsHeatmap")
            survey.removeValue(forKey: "heatmapRadiusMeters")
            survey.removeValue(forKey: "heatmapRanges")
            survey.removeValue(forKey: "heatmapBandScope")
            dictionary["survey"] = survey
            object = dictionary
        }
        let data = try JSONSerialization.data(withJSONObject: object)

        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        XCTAssertEqual(decoded.appearance, .dark)
        XCTAssertEqual(decoded.survey.heatmapDetail, .high)
        XCTAssertEqual(decoded.survey.heatmapOpacity, 0.5)
        XCTAssertTrue(decoded.survey.showsHeatmap)
        XCTAssertEqual(decoded.survey.heatmapRadiusMeters, 5)
        XCTAssertTrue(decoded.survey.heatmapRanges.isEmpty)
        XCTAssertEqual(decoded.survey.heatmapBandScope, "all")
    }

    func testExportImportRoundTrip() throws {
        let store = AppSettingsStore(defaults: defaults)
        var settings = store.settings
        settings.appearance = .dark
        settings.rowDensity = 24
        store.save(settings)

        let data = try store.exportData()
        let imported = AppSettingsStore(defaults: defaults)
        try imported.importData(data)
        XCTAssertEqual(imported.settings, settings)
    }

    func testInvalidImportIsRejected() {
        let store = AppSettingsStore(defaults: defaults)
        XCTAssertThrowsError(try store.importData(Data("not json".utf8)))
    }

    func testMenuBarMeterDefaultsAndLegacyMirror() {
        let store = AppSettingsStore(defaults: defaults)
        XCTAssertEqual(store.settings.menuBar.metric, .throughput)
        XCTAssertEqual(store.settings.menuBar.labelStyle, .iconAndGraph)
        XCTAssertEqual(store.settings.menuBar.unit, .bits)

        var settings = store.settings
        settings.menuBar.metric = .latency
        settings.menuBar.labelStyle = .iconAndNumber
        settings.menuBar.unit = .bytes
        store.save(settings)

        XCTAssertEqual(defaults.string(forKey: "LanFi.menuBar.metric"), "latency")
        XCTAssertEqual(defaults.string(forKey: "LanFi.menuBar.style"), "iconAndNumber")
        XCTAssertEqual(defaults.string(forKey: "LanFi.menuBar.unit"), "bytes")

        let reloaded = AppSettingsStore(defaults: defaults)
        XCTAssertEqual(reloaded.settings.menuBar, settings.menuBar)
    }

    func testSettingsWithoutMenuBarKeyStillDecode() throws {
        // Settings written before the menu-bar meter existed must keep their values.
        var settings = AppSettings()
        settings.appearance = .dark
        var object = try JSONSerialization.jsonObject(with: JSONEncoder().encode(settings))
        if var dictionary = object as? [String: Any] {
            dictionary.removeValue(forKey: "menuBarMeter")
            object = dictionary
        }
        let data = try JSONSerialization.data(withJSONObject: object)
        let decoded = try JSONDecoder().decode(AppSettings.self, from: data)
        XCTAssertEqual(decoded.appearance, .dark)
        XCTAssertEqual(decoded.menuBar, AppSettings.MenuBarMeterSettings())
    }

    /// A screen may write a settings key directly (an `@AppStorage` toggle, a
    /// key written before this store existed). The next save from General
    /// Settings must keep that value instead of writing the older model back.
    func testDirectKeyWritesSurviveASave() {
        let store = AppSettingsStore(defaults: defaults)
        var settings = store.settings
        settings.highContrast = true

        defaults.set(false, forKey: AppSettingsKey.scanOnLaunch.rawValue)
        defaults.set(false, forKey: AppSettingsKey.toolbarSearch.rawValue)
        defaults.set(10.0, forKey: AppSettingsKey.refreshInterval.rawValue)
        defaults.set(false, forKey: AppSettingsKey.hideEmptyGraphs.rawValue)
        defaults.set("latency", forKey: AppSettingsKey.menuBarMetric.rawValue)
        defaults.set("bytes", forKey: AppSettingsKey.menuBarUnit.rawValue)
        defaults.set("dark", forKey: AppSettingsKey.appearance.rawValue)
        defaults.set(24.0, forKey: AppSettingsKey.rowDensity.rawValue)

        store.save(settings)

        let saved = store.settings
        XCTAssertFalse(saved.scanOnLaunch)
        XCTAssertFalse(saved.toolbarSearch)
        XCTAssertEqual(saved.refreshInterval, 10)
        XCTAssertFalse(saved.hideEmptyGraphs)
        XCTAssertEqual(saved.menuBar.metric, .latency)
        XCTAssertEqual(saved.menuBar.unit, .bytes)
        XCTAssertEqual(saved.appearance, .dark)
        XCTAssertEqual(saved.rowDensity, 24)
        XCTAssertTrue(saved.highContrast)

        // The keys themselves keep the direct value too, so @AppStorage readers
        // stay live after the save.
        XCTAssertEqual(defaults.object(forKey: AppSettingsKey.scanOnLaunch.rawValue) as? Bool, false)
        XCTAssertEqual(defaults.double(forKey: AppSettingsKey.rowDensity.rawValue), 24)
    }

    func testNormalizeClampsUnsupportedValues() {
        var settings = AppSettings()
        settings.rowDensity = 99
        settings.refreshInterval = 0
        settings.normalize()

        XCTAssertEqual(settings.rowDensity, 30)
        XCTAssertEqual(settings.refreshInterval, 3)
    }
}
