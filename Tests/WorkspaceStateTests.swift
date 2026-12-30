import XCTest

final class WorkspaceStateTests: XCTestCase {
    // MARK: - History chart mode

    func testChartSelectionUsesOnlyVisibleMeasurements() {
        XCTAssertEqual(HistoryChartMode.noise.visibleValues(signal: -48, noise: -92), [-92])
        XCTAssertEqual(HistoryChartMode.noise.visibleValues(signal: -48, noise: nil), [])
        XCTAssertEqual(HistoryChartMode.signal.visibleValues(signal: -48, noise: -92), [-48])
        XCTAssertEqual(HistoryChartMode.both.visibleValues(signal: -48, noise: -92), [-48, -92])
        XCTAssertEqual(HistoryChartMode.both.visibleValues(signal: -48, noise: nil), [-48])
    }

    func testHistoryChartModeFlags() {
        XCTAssertTrue(HistoryChartMode.signal.showsSignal)
        XCTAssertFalse(HistoryChartMode.signal.showsNoise)
        XCTAssertFalse(HistoryChartMode.noise.showsSignal)
        XCTAssertTrue(HistoryChartMode.noise.showsNoise)
        XCTAssertTrue(HistoryChartMode.both.showsSignal)
        XCTAssertTrue(HistoryChartMode.both.showsNoise)
        XCTAssertEqual(
            HistoryChartMode.allCases.compactMap { HistoryChartMode(rawValue: $0.rawValue) }.count,
            3)
    }

    // MARK: - Visibility advice

    func testSixGHzPreferredScanningChannel() {
        let psc = makeNetwork(band: .band6, channel: 37)
        let advice = VisibilityAdvisor.advice(for: psc)
        XCTAssertEqual(advice.map(\.kind), [.preferredScanning])

        let nonPSC = makeNetwork(band: .band6, channel: 33)
        let hint = VisibilityAdvisor.advice(for: nonPSC)
        XCTAssertEqual(hint.map(\.kind), [.notPreferredScanning])
        XCTAssertTrue(hint.first?.detail.lowercased().contains("passive") ?? false)
    }

    func testDFSAndHiddenSSIDAdvice() {
        let dfs = makeNetwork(band: .band5, channel: 52)
        XCTAssertEqual(VisibilityAdvisor.advice(for: dfs).map(\.kind), [.dfs])

        let hidden = makeNetwork(ssid: "")
        XCTAssertEqual(VisibilityAdvisor.advice(for: hidden).map(\.kind), [.hiddenSSID])

        let plain = makeNetwork(band: .band5, channel: 36)
        XCTAssertTrue(VisibilityAdvisor.advice(for: plain).isEmpty)
        XCTAssertFalse(VisibilityAdvisor.emptyScanHint.isEmpty)
    }

    // MARK: - Workspace placeholder

    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    func testFilteredOutranksOtherStates() {
        let placeholder = WorkspacePlaceholderEvaluator.evaluate(
            scanHealth: .healthy, visibleCount: 0, totalCount: 5, hasActiveFilters: true,
            lastScan: now, isSessionLoaded: false, scanInterval: 3, now: now)
        XCTAssertEqual(placeholder, .filtered)
    }

    func testPermissionAndHardwareStates() {
        XCTAssertEqual(
            WorkspacePlaceholderEvaluator.evaluate(
                scanHealth: .permissionDenied, visibleCount: 0, totalCount: 0,
                hasActiveFilters: false, lastScan: nil, isSessionLoaded: false, scanInterval: 3,
                now: now),
            .noPermission)
        XCTAssertEqual(
            WorkspacePlaceholderEvaluator.evaluate(
                scanHealth: .noWiFiHardware, visibleCount: 0, totalCount: 0,
                hasActiveFilters: false, lastScan: nil, isSessionLoaded: false, scanInterval: 3,
                now: now),
            .noWiFiHardware)
        XCTAssertEqual(
            WorkspacePlaceholderEvaluator.evaluate(
                scanHealth: .scanFailed("Wi-Fi is off"), visibleCount: 0, totalCount: 0,
                hasActiveFilters: false, lastScan: nil, isSessionLoaded: false, scanInterval: 3,
                now: now),
            .scanFailed("Wi-Fi is off"))
    }

    func testNoScanBeforeTheFirstResult() {
        XCTAssertEqual(
            WorkspacePlaceholderEvaluator.evaluate(
                scanHealth: .healthy, visibleCount: 0, totalCount: 0, hasActiveFilters: false,
                lastScan: nil, isSessionLoaded: false, scanInterval: 3, now: now),
            .noScan)
        // A completed scan with zero networks is an empty result, not "no scan yet".
        XCTAssertEqual(
            WorkspacePlaceholderEvaluator.evaluate(
                scanHealth: .noNetworks, visibleCount: 0, totalCount: 0, hasActiveFilters: false,
                lastScan: nil, isSessionLoaded: false, scanInterval: 3, now: now),
            .noNetworks)
    }

    func testStaleDataAfterTheThreshold() {
        let staleScan = now.addingTimeInterval(-120)
        XCTAssertEqual(
            WorkspacePlaceholderEvaluator.evaluate(
                scanHealth: .healthy, visibleCount: 4, totalCount: 4, hasActiveFilters: false,
                lastScan: staleScan, isSessionLoaded: false, scanInterval: 3, now: now),
            .staleData(staleScan))
    }

    func testFreshScanAndLoadedSessionAreHealthy() {
        let recent = now.addingTimeInterval(-2)
        XCTAssertEqual(
            WorkspacePlaceholderEvaluator.evaluate(
                scanHealth: .healthy, visibleCount: 4, totalCount: 4, hasActiveFilters: false,
                lastScan: recent, isSessionLoaded: false, scanInterval: 3, now: now),
            .none)
        // A loaded session pauses scanning on purpose, so old data is not stale.
        XCTAssertEqual(
            WorkspacePlaceholderEvaluator.evaluate(
                scanHealth: .healthy, visibleCount: 4, totalCount: 4, hasActiveFilters: false,
                lastScan: now.addingTimeInterval(-3600), isSessionLoaded: true, scanInterval: 3,
                now: now),
            .none)
    }

    func testStaleThresholdFollowsTheScanInterval() {
        XCTAssertEqual(WorkspacePlaceholderEvaluator.staleAfter(3), 45)
        XCTAssertEqual(WorkspacePlaceholderEvaluator.staleAfter(30), 300)
    }
}

// MARK: - B02 workspace state matrix

final class WorkspaceStateMatrixTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_700_000_000)

    private func evaluate(
        health: ScanHealth = .healthy,
        visible: Int = 0,
        total: Int = 0,
        filters: Bool = false,
        lastScan: Date? = nil,
        session: Bool = false,
        sessionDate: Date? = nil,
        interval: TimeInterval = 3,
        effective: TimeInterval? = nil,
        scanning: Bool = false,
        paused: Bool = false,
        mode: ScanMode = .active
    ) -> WorkspacePlaceholder {
        WorkspacePlaceholderEvaluator.evaluate(
            scanHealth: health, visibleCount: visible, totalCount: total,
            hasActiveFilters: filters, lastScan: lastScan, isSessionLoaded: session,
            scanInterval: interval, effectiveScanInterval: effective, isScanning: scanning,
            isAutoScanPaused: paused, scanMode: mode, sessionDate: sessionDate, now: now)
    }

    func testSuccessfulEmptyScanIsNotNoScan() {
        XCTAssertEqual(evaluate(health: .noNetworks), .noNetworks)
        XCTAssertEqual(evaluate(health: .noNetworks, lastScan: now), .noNetworks)
    }

    func testFirstScanShowsScanningInsteadOfNoScan() {
        XCTAssertEqual(evaluate(scanning: true), .scanning)
        // Rows already on screen stay visible while a scan runs.
        XCTAssertEqual(evaluate(visible: 4, total: 4, scanning: true), .none)
    }

    func testPausedIsSeparateFromStaleAndKeepsDate() {
        let old = now.addingTimeInterval(-3600)
        XCTAssertEqual(
            evaluate(visible: 4, total: 4, lastScan: old, paused: true),
            .paused(old))
        XCTAssertEqual(
            evaluate(lastScan: old, mode: .passive),
            .paused(old))
        XCTAssertEqual(
            evaluate(visible: 4, total: 4, lastScan: now, paused: true),
            .paused(now))
    }

    func testArchiveDoesNotReportStale() {
        let old = now.addingTimeInterval(-3600)
        XCTAssertEqual(
            evaluate(visible: 4, total: 4, lastScan: old, session: true, sessionDate: old),
            .none)
        XCTAssertEqual(
            evaluate(lastScan: old, session: true, sessionDate: old),
            .archive(old))
        XCTAssertEqual(
            evaluate(lastScan: old, session: true, sessionDate: old, paused: true),
            .archive(old))
    }

    func testEffectiveIntervalControlsStaleThreshold() {
        let recent = now.addingTimeInterval(-120)
        // Effective low-power/background interval stretches the stale window.
        XCTAssertEqual(
            evaluate(visible: 4, total: 4, lastScan: recent, interval: 3, effective: 30),
            .none)
        XCTAssertEqual(
            evaluate(visible: 4, total: 4, lastScan: recent, interval: 3, effective: 3),
            .staleData(recent))
    }

    func testFiltersStillWinWhenRowsAreHidden() {
        XCTAssertEqual(
            evaluate(visible: 0, total: 5, filters: true, scanning: true, paused: true),
            .filtered)
    }

    func testPermissionHardwareAndFailureStates() {
        XCTAssertEqual(evaluate(health: .permissionDenied, scanning: true), .noPermission)
        XCTAssertEqual(evaluate(health: .noWiFiHardware), .noWiFiHardware)
        XCTAssertEqual(evaluate(health: .scanFailed("boom")), .scanFailed("boom"))
    }

    func testStaleThresholdUsesInterval() {
        XCTAssertEqual(WorkspacePlaceholderEvaluator.staleAfter(3), 45)
        XCTAssertEqual(WorkspacePlaceholderEvaluator.staleAfter(30), 300)
    }
}
