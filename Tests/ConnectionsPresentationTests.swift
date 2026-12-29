import LanFiCore
import XCTest

final class ConnectionsTablePresentationTests: XCTestCase {
    private func connection(
        process: String = "Safari", pid: Int = 42, transport: String = "TCP",
        local: String = "10.0.0.2:52211", remote: String = "93.184.216.34:443",
        state: String = "ESTABLISHED"
    ) -> OpenConnection {
        OpenConnection(
            id: "\(pid)|\(transport)|\(local)|\(remote)|\(state)", process: process, pid: pid,
            user: "demo", protocolName: "IPv4", transport: transport, local: local,
            remote: remote, state: state)
    }

    private func fixture() -> [OpenConnection] {
        [
            connection(process: "worker", pid: 100, local: "10.0.0.2:5001", remote: "1.1.1.1:443"),
            connection(process: "worker", pid: 100, local: "10.0.0.2:5001", remote: "8.8.8.8:443"),
            connection(process: "worker", pid: 200, local: "10.0.0.2:5002", remote: "9.9.9.9:443"),
            connection(process: "Mail", pid: 300, local: "*:*", remote: "—", state: "—"),
        ]
    }

    func testProcessGroupsKeepTwoSameNameProcessesSeparateAndChildrenInside() {
        let rows = fixture()
        let groups = ConnectionGrouping.byProcess(rows)
        XCTAssertEqual(groups.count, 3)
        XCTAssertEqual(groups.filter { $0.id == "worker|100" }.count, 1)
        XCTAssertEqual(groups.filter { $0.id == "worker|200" }.count, 1)
        XCTAssertEqual(groups.first { $0.id == "worker|100" }?.connections.count, 2)

        let presentation = ConnectionsTablePresentation(
            connections: rows, query: "", mode: .process, expanded: ["worker|100", "worker|200"],
            selectedID: nil, rules: [])
        let sorter = TableSorter(
            columns: [
                SortColumn<ConnectionTableRow>(id: "local", title: "Local") { row in
                    switch row {
                    case .group(let group): return .text(group.local)
                    case .connection(let connection): return .text(connection.local)
                    }
                }
            ], initialKey: "local")
        let sorted = sorter.sorted(
            presentation.rows,
            grouping: AppTableGrouping(isSectionStart: { row in
                if case .group = row { return true }
                return false
            }))
        var currentGroup: String?
        for row in sorted {
            switch row {
            case .group(let group):
                currentGroup = group.id
            case .connection(let connection):
                XCTAssertTrue(
                    connection.process == "worker"
                        && (currentGroup == "worker|100" || currentGroup == "worker|200"),
                    "A child must stay below its own group after sorting")
            }
        }
    }

    func testFilterHidesChildAndSelectionWithoutShowingAnotherDevice() {
        let rows = fixture()
        let selected = ConnectionTableRowID.connection(rows[2])
        let presentation = ConnectionsTablePresentation(
            connections: rows, query: "8.8.8.8", mode: .process,
            expanded: ["worker|100", "worker|200"], selectedID: selected, rules: [])
        XCTAssertEqual(presentation.filtered.count, 1)
        XCTAssertEqual(presentation.groups.map(\.id), ["worker|100"])
        XCTAssertNil(presentation.selectedConnection)
        XCTAssertNil(presentation.selectedRowID)
        XCTAssertEqual(presentation.summary.selected, 0)
        XCTAssertEqual(presentation.summary.visible, 1)
        XCTAssertEqual(presentation.summary.total, 4)

        let visibleSelection = ConnectionTableRowID.connection(rows[1])
        let visible = ConnectionsTablePresentation(
            connections: rows, query: "8.8.8.8", mode: .process, expanded: ["worker|100"],
            selectedID: visibleSelection, rules: [])
        XCTAssertEqual(visible.selectedConnection?.remote, "8.8.8.8:443")
        XCTAssertEqual(visible.summary.selected, 1)
    }

    func testPIDReplacementDoesNotMoveSelectionToAnotherProcess() {
        let original = connection(process: "worker", pid: 100, local: "10.0.0.2:5001")
        let selectedID = ConnectionTableRowID.connection(original)
        let replaced = connection(
            process: "intruder", pid: 100, local: "10.0.0.2:5001", remote: "1.1.1.1:443")
        let presentation = ConnectionsTablePresentation(
            connections: [replaced], query: "", mode: .socket, expanded: ["10.0.0.2:5001"],
            selectedID: selectedID, rules: [])
        XCTAssertNil(presentation.selectedConnection)
        XCTAssertNil(presentation.selectedRowID)
    }

    func testSummaryKeepsUnknownExposureNonZeroAndCopyUsesTheScope() {
        let rows = fixture()
        let presentation = ConnectionsTablePresentation(
            connections: rows, query: "", mode: .socket, expanded: [], selectedID: nil, rules: [])
        let summary = presentation.summary
        XCTAssertEqual(summary.unknown, 1)
        XCTAssertTrue(summary.unknownRateText.contains("25%"))
        XCTAssertFalse(summary.unknownRateText.hasPrefix("0%"))

        let empty = ConnectionsTablePresentation(
            connections: [], query: "", mode: .socket, expanded: [], selectedID: nil,
            rules: [])
        XCTAssertEqual(empty.summary.unknownRateText, "—")

        let selectedID = ConnectionTableRowID.connection(rows[0])
        let visibleCopy = ConnectionsTablePresentation.copyText(
            connections: [rows[0]], selectedID: selectedID, scope: .visible)
        XCTAssertTrue(visibleCopy.contains("worker"))
        XCTAssertTrue(visibleCopy.contains("1.1.1.1"))
        XCTAssertFalse(visibleCopy.contains("Mail"))

        let selectedCopy = ConnectionsTablePresentation.copyText(
            connections: rows, selectedID: selectedID, scope: .selected)
        XCTAssertEqual(selectedCopy.split(separator: "\n").count, 1)
        XCTAssertTrue(selectedCopy.contains("1.1.1.1"))
        XCTAssertFalse(selectedCopy.contains("Mail"))
        XCTAssertEqual(
            ConnectionsTablePresentation.copyText(
                connections: rows, selectedID: "gone", scope: .selected), "")
    }
}

final class TrafficTablePresentationTests: XCTestCase {
    private func delta(
        _ process: String, pid: Int, received: UInt64 = 10, sent: UInt64 = 2,
        rxRate: Double = 1, txRate: Double = 0.5
    ) -> ProcessTrafficDelta {
        ProcessTrafficDelta(
            process: process, pid: pid, receivedBytes: received, sentBytes: sent,
            receivedBytesPerSecond: rxRate, sentBytesPerSecond: txRate)
    }

    private func fixture() -> [ProcessTrafficDelta] {
        [
            delta("worker", pid: 10, rxRate: 100),
            delta("worker", pid: 20, rxRate: 50),
            delta("Mail", pid: 30, rxRate: 10),
            delta("", pid: 0, rxRate: 999),
            delta("-", pid: 40, rxRate: 999),
        ]
    }

    private func presentation(
        rows: [ProcessTrafficDelta], query: String = "", mode: TrafficGroupMode = .process,
        expanded: Set<String> = [], selectedID: String? = nil
    ) -> TrafficTablePresentation {
        TrafficTablePresentation(
            rows: rows, query: query, mode: mode, expanded: expanded,
            selectedID: selectedID, rules: [], appName: { _ in nil })
    }

    func testUnknownProcessRowsAreSkippedCountedAndNeverRateZero() {
        let rows = fixture()
        let subject = presentation(rows: rows)
        XCTAssertEqual(subject.filtered.count, 3)
        XCTAssertEqual(subject.summary.total, 5)
        XCTAssertEqual(subject.summary.visible, 3)
        XCTAssertEqual(subject.summary.unknown, 2)
        XCTAssertTrue(subject.summary.unknownRateText.contains("40%"))
        XCTAssertFalse(subject.summary.unknownRateText.hasPrefix("0%"))
        XCTAssertFalse(subject.filtered.contains { $0.process.isEmpty || $0.process == "-" })

        let clean = presentation(rows: [delta("Mail", pid: 30, rxRate: 12)])
        XCTAssertEqual(clean.summary.unknownRateText, "0% unknown")
        XCTAssertEqual(clean.totalReceived, 12)
    }

    func testTrafficGroupsExpandFilterAndSelectionStayStable() {
        let rows = fixture().filter { !$0.process.isEmpty && $0.process != "-" }
        let worker = rows[1]
        let selectedID = ConnectionTableRowID.process(worker)
        let expanded = presentation(
            rows: rows, mode: .process, expanded: ["process|worker"], selectedID: selectedID)
        XCTAssertEqual(expanded.groups.count, 2)
        XCTAssertEqual(expanded.groups.first?.rows.count, 2)
        XCTAssertEqual(expanded.selectedProcess?.pid, 20)
        XCTAssertEqual(expanded.summary.selected, 1)
        XCTAssertEqual(expanded.summary.visible, 3)

        let collapsed = presentation(rows: rows, mode: .process, expanded: [])
        XCTAssertEqual(collapsed.tableRows.count, 2)
        XCTAssertNil(collapsed.selectedProcess)
        XCTAssertEqual(collapsed.summary.selected, 0)

        let hidden = presentation(
            rows: rows, query: "Mail", mode: .process, expanded: ["process|worker"],
            selectedID: selectedID)
        XCTAssertEqual(hidden.filtered.map(\.process), ["Mail"])
        XCTAssertNil(hidden.selectedProcess)

        let replaced = [delta("intruder", pid: 20, rxRate: 50)]
        let reuse = presentation(
            rows: replaced, mode: .process, expanded: ["process|intruder"], selectedID: selectedID)
        XCTAssertNil(reuse.selectedProcess)
    }

    func testTrafficCopyUsesVisibleAndSelectedScope() {
        let rows = fixture().filter { !$0.process.isEmpty && $0.process != "-" }
        let selected = ConnectionTableRowID.process(rows[0])
        let visible = TrafficTablePresentation.copyText(
            rows: [rows[0], rows[2]], selectedID: selected, scope: .visible)
        XCTAssertTrue(visible.contains("worker"))
        XCTAssertTrue(visible.contains("Mail"))
        let selectedOnly = TrafficTablePresentation.copyText(
            rows: rows, selectedID: selected, scope: .selected)
        XCTAssertEqual(selectedOnly.split(separator: "\n").count, 1)
        XCTAssertTrue(selectedOnly.contains("worker"))
        XCTAssertFalse(selectedOnly.contains("Mail"))
    }

    func testCaptureAndWatcherStatesAreExplicit() {
        XCTAssertEqual(
            TrafficCapturePresentation(
                enabled: false, isLoading: false, lastSampleAt: nil, errorMessage: nil
            ).state, .off)
        XCTAssertEqual(
            TrafficCapturePresentation(
                enabled: true, isLoading: true, lastSampleAt: nil, errorMessage: nil
            ).state, .pending)
        let at = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(
            TrafficCapturePresentation(
                enabled: true, isLoading: false, lastSampleAt: at, errorMessage: nil
            ).state, .active(lastSampleAt: at))
        XCTAssertEqual(
            TrafficCapturePresentation(
                enabled: true, isLoading: false, lastSampleAt: at, errorMessage: "denied"
            ).state, .failed("denied"))

        let watch = ListenerWatchPresentation(
            isWatching: true, isSampling: false, lastSampleAt: at, errorMessage: nil)
        XCTAssertEqual(watch.state, .active(lastSampleAt: at))
        XCTAssertTrue(watch.sourceText.contains("read-only"))
        XCTAssertTrue(watch.sourceText.contains("password"))
        XCTAssertEqual(
            ListenerWatchPresentation(
                isWatching: false, isSampling: false, lastSampleAt: at, errorMessage: nil
            ).state, .off)
    }

    func testDomainAttributionKeepsSourceAndUncertainty() {
        var attribution = AppDomainAttribution.empty
        attribution.record(app: "Safari", domain: "example.com", source: .harHint)
        attribution.record(app: "Mail", domain: "mail.example.com", source: .reverseDNS)
        attribution.record(app: "UnknownApp", domain: "legacy.example.com")
        let rows = DomainAttributionPresentation(
            attribution: attribution, unknownEndpoints: 2
        ).rows
        let safari = rows.first { $0.app == "Safari" }
        XCTAssertEqual(safari?.source, .harHint)
        XCTAssertFalse(safari?.isUncertain ?? true)
        let mail = rows.first { $0.app == "Mail" }
        XCTAssertEqual(mail?.source, .reverseDNS)
        XCTAssertTrue(mail?.isUncertain ?? false)
        XCTAssertTrue(rows.first { $0.app == "UnknownApp" }?.isUncertain ?? false)
        XCTAssertTrue(
            DomainAttributionPresentation(attribution: attribution, unknownEndpoints: 2)
                .sourceSummary.contains("2"))
    }
}

final class ConnectionRulesApplyTests: XCTestCase {
    private func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("lanfi-rules-e10-\(UUID().uuidString)", isDirectory: true)
    }

    func testFailedWriteRollsBackAndKeepsTheErrorOnTheSameRule() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = ConnectionBlockRuleStore(directory: directory)
        let model = ConnectionRulesModel(store: store)
        let rule = ConnectionBlockRule(scope: .process, value: "worker")
        XCTAssertNil(model.add(rule))
        XCTAssertEqual(model.rules.count, 1)
        XCTAssertTrue(model.rowErrors.isEmpty)

        let fileURL = directory.appendingPathComponent("block-rules.json")
        try FileManager.default.removeItem(at: fileURL)
        try FileManager.default.createDirectory(at: fileURL, withIntermediateDirectories: true)

        XCTAssertNotNil(model.setEnabled(false, id: rule.id))
        XCTAssertEqual(model.rules.first?.isEnabled, true, "A refused write must not look active")
        XCTAssertNotNil(model.rowErrors[rule.id])
        XCTAssertTrue(model.pendingRuleIDs.isEmpty)
        XCTAssertNotNil(model.lastError)
        model.clearRowError(rule.id)
        XCTAssertNil(model.rowErrors[rule.id])

        var edited = rule
        edited.value = "other"
        XCTAssertNotNil(model.update(edited))
        XCTAssertEqual(model.rules.first?.value, "worker")
        XCTAssertNotNil(model.rowErrors[rule.id])

        XCTAssertNotNil(model.remove(id: rule.id))
        XCTAssertEqual(model.rules.count, 1)
        XCTAssertNotNil(model.rowErrors[rule.id])

        var importResult: ConnectionRulesModel.ImportResult?
        XCTAssertThrowsError(
            try {
                importResult = try model.importData(try model.exportData())
            }())
        XCTAssertNil(importResult)
        XCTAssertEqual(model.rules.first?.value, "worker")
    }

    func testFailedAddAndRemoveAllLeaveTheListUnchanged() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(
            at: directory.appendingPathComponent("block-rules.json"),
            withIntermediateDirectories: true)
        let model = ConnectionRulesModel(store: ConnectionBlockRuleStore(directory: directory))
        let rule = ConnectionBlockRule(scope: .application, value: "Mail")
        XCTAssertNotNil(model.add(rule))
        XCTAssertTrue(model.rules.isEmpty)
        XCTAssertNotNil(model.rowErrors[rule.id])
        XCTAssertNil(model.removeAll())
        XCTAssertTrue(model.rules.isEmpty)
    }

    func testRulePreviewNamesTheAdvisoryTemplateAndValidation() {
        let preview = RuleEditorPreview(scope: .port, value: " 443 ")
        XCTAssertTrue(preview.isValid)
        XCTAssertEqual(preview.value, "443")
        XCTAssertEqual(preview.scopeTitle, BlockRuleScope.port.title)
        XCTAssertEqual(preview.templateTitle, RuleEnforcement.advisory.title)
        XCTAssertEqual(preview.templateDetail, RuleEnforcement.advisory.summary)
        XCTAssertEqual(preview.hint, BlockRuleScope.port.hint)
        XCTAssertFalse(RuleEditorPreview(scope: .remoteHost, value: "  ").isValid)
    }

    func testBackFromRulesKeepsTheRulesTab() {
        var history = ToolHistory(.openConnections)
        history.visit(.openConnections, subroute: "rules")
        history.visit(.processTraffic)
        XCTAssertEqual(history.current.connectionsTab, "traffic")
        history.goBack()
        XCTAssertEqual(history.current.connectionsTab, "rules")
    }
}
