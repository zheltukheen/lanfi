import XCTest
import LanFiCore

final class PortScanPresentationTests: XCTestCase {
    private func result(
        _ port: UInt16, state: PortState, service: String? = nil, ms: Double? = nil,
        detail: String? = nil
    ) -> PortScanResult {
        PortScanResult(
            port: port, service: service, state: state, responseMilliseconds: ms, detail: detail)
    }

    func testSamePortOnTCPAndUDPHasDifferentStableIDs() {
        let tcp = result(53, state: .open, service: "DNS", ms: 1.2)
        let udp = result(53, state: .filtered, detail: String(repeating: "verbose detail ", count: 30))
        let tcpID = PortScanRow(transport: .tcp, result: tcp).id
        let udpID = PortScanRow(transport: .udp, result: udp).id
        XCTAssertNotEqual(tcpID, udpID)
        XCTAssertEqual(tcpID, "tcp|53")
        XCTAssertEqual(udpID, "udp|53")

        let tcpSelection = PortScanPresentation(
            host: "example.com", portSpec: "53", tcpResults: [tcp], udpResults: [udp],
            isRunning: false, totalPorts: 1, errorMessage: nil, selectedID: tcpID)
        XCTAssertEqual(tcpSelection.selectedRow?.transport, .tcp)
        XCTAssertEqual(tcpSelection.selectedRow?.stateName, "Open")

        let udpSelection = PortScanPresentation(
            host: "example.com", portSpec: "53", tcpResults: [tcp], udpResults: [udp],
            isRunning: false, totalPorts: 1, errorMessage: nil, selectedID: udpID)
        XCTAssertEqual(udpSelection.selectedRow?.transport, .udp)
        XCTAssertEqual(udpSelection.selectedRow?.stateName, "Filtered")
        XCTAssertEqual(udpSelection.selectedRow?.detailText, udp.detail)
        XCTAssertEqual(udpSelection.selectedRow?.detailText.count, 30 * "verbose detail ".count)
        XCTAssertFalse(udpSelection.selectedRow?.responseText == "0.0 ms")
    }

    func testSelectionDisappearsWhenItsRowIsGone() {
        let tcp = result(80, state: .open)
        let presentation = PortScanPresentation(
            host: "example.com", portSpec: "80", tcpResults: [tcp], udpResults: [],
            isRunning: false, totalPorts: 1, errorMessage: nil, selectedID: "udp|53")
        XCTAssertNil(presentation.selectedRowID)
        XCTAssertNil(presentation.selectedRow)
        XCTAssertEqual(
            PortScanPresentation.copyText(
                host: "example.com", rows: presentation.visibleRows, selectedID: "udp|53",
                scope: .selected("udp|53")), "")
    }

    func testPhasesCoverEmptyLoadingPartialCompleteAndFailure() {
        let one = result(80, state: .open)
        let empty = PortScanPresentation(
            host: "example.com", portSpec: "80,443", tcpResults: [], udpResults: [],
            isRunning: false, totalPorts: 0, errorMessage: nil, selectedID: nil)
        XCTAssertEqual(empty.phase, .empty)
        XCTAssertEqual(empty.statusText, String(localized: "Ready"))

        let loading = PortScanPresentation(
            host: "example.com", portSpec: "80,443", tcpResults: [], udpResults: [],
            isRunning: true, totalPorts: 2, errorMessage: nil, selectedID: nil)
        XCTAssertEqual(loading.phase, .loading(completed: 0, total: 2))
        XCTAssertEqual(loading.statusText, "Scanning 0/2")

        let partial = PortScanPresentation(
            host: "example.com", portSpec: "80,443", tcpResults: [one], udpResults: [],
            isRunning: true, totalPorts: 2, errorMessage: nil, selectedID: nil)
        XCTAssertEqual(partial.phase, .partial(completed: 1, total: 2))

        let complete = PortScanPresentation(
            host: "example.com", portSpec: "80,443", tcpResults: [one], udpResults: [],
            isRunning: false, totalPorts: 2, errorMessage: nil, selectedID: nil)
        XCTAssertEqual(complete.phase, .complete)
        XCTAssertEqual(complete.statusText, "1/1 open")

        let failed = PortScanPresentation(
            host: "example.com", portSpec: "bad", tcpResults: [], udpResults: [],
            isRunning: false, totalPorts: 0, errorMessage: "Enter at least one port.", selectedID: nil)
        XCTAssertEqual(failed.phase, .failed("Enter at least one port."))
        XCTAssertEqual(failed.statusText, String(localized: "Ready"))
    }

    func testStateNamesAreSeparateAndCopyUsesTheScope() {
        let tcp = [
            result(80, state: .open, service: "HTTP", ms: 2.1),
            result(443, state: .closed),
            result(8080, state: .filtered, detail: "no answer"),
        ]
        let udp = result(53, state: .filtered, detail: "udp no answer")
        let presentation = PortScanPresentation(
            host: "example.com", portSpec: "80,443,8080", tcpResults: tcp, udpResults: [udp],
            isRunning: false, totalPorts: 3, errorMessage: nil, selectedID: "tcp|80")
        let names = presentation.visibleRows.map(\.stateName)
        XCTAssertEqual(Set(names).count, 3)
        XCTAssertEqual(presentation.tcpRows.map(\.stateName), ["Open", "Closed", "Filtered"])
        XCTAssertEqual(presentation.udpRows.map(\.stateName), ["Filtered"])

        let visible = presentation.copyText
        XCTAssertTrue(visible.contains("80/tcp"))
        XCTAssertTrue(visible.contains("53/udp"))
        XCTAssertTrue(visible.contains("Closed"))
        XCTAssertTrue(visible.contains("Filtered"))
        XCTAssertEqual(visible.split(separator: "\n").count, 5)

        let selected = PortScanPresentation.copyText(
            host: "example.com", rows: presentation.visibleRows, selectedID: "tcp|80",
            scope: .selected("tcp|80"))
        XCTAssertEqual(selected.split(separator: "\t").count, 4)
        XCTAssertTrue(selected.contains("80/tcp"))
        XCTAssertFalse(selected.contains("53/udp"))
    }

    func testSortingKeepsBothProtocolsForTheSamePort() {
        let rows = [
            PortScanRow(transport: .udp, result: result(53, state: .filtered)),
            PortScanRow(transport: .tcp, result: result(53, state: .open)),
            PortScanRow(transport: .tcp, result: result(22, state: .open)),
        ]
        let sorter = TableSorter(
            columns: [
                SortColumn<PortScanRow>(id: "port", title: "Port") {
                    .number(Int($0.result.port))
                }
            ], initialKey: "port")
        let sorted = sorter.sorted(rows)
        XCTAssertEqual(sorted.map(\.result.port), [22, 53, 53])
        XCTAssertEqual(sorted.suffix(2).map(\.id), ["udp|53", "tcp|53"])
        XCTAssertEqual(Set(sorted.map(\.id)).count, 3)
    }

    func testPathCheckAliasUsesThePortScanScreen() {
        XCTAssertEqual(ToolboxTool.pathCheck.screen, .portScan)
        XCTAssertEqual(ToolboxTool.pathCheck.sidebarHost, .portScan)
        XCTAssertFalse(ToolboxTool.pathCheck.showsInSidebar)
    }
}

final class SubnetPresentationTests: XCTestCase {
    private func presentation(_ input: String) -> SubnetPresentation {
        let subnet = SubnetCalculator.parse(input)
        return SubnetPresentation(
            input: input, result: subnet,
            errorMessage: subnet == nil ? "Explain the invalid input" : nil)
    }

    func testSpecialPurposeSubnetsKeepTheirWordingAndCounts() {
        let all = presentation("0.0.0.0/0")
        XCTAssertEqual(all.cidrText, "0.0.0.0/0")
        XCTAssertEqual(all.totalAddressesText, "4294967296")
        XCTAssertEqual(all.usableHostsText, "4294967294")
        XCTAssertEqual(all.networkClassText, "—")
        XCTAssertFalse(all.rangeNote.contains("/31"))
        XCTAssertFalse(all.classNote.isEmpty)

        let slash24 = presentation("192.168.1.10/24")
        XCTAssertEqual(slash24.networkText, "192.168.1.0")
        XCTAssertEqual(slash24.broadcastText, "192.168.1.255")
        XCTAssertEqual(slash24.netmaskText, "255.255.255.0")
        XCTAssertEqual(slash24.prefixText, "/24")
        XCTAssertEqual(slash24.usableRangeText, "192.168.1.1 – 192.168.1.254")
        XCTAssertEqual(slash24.totalAddressesText, "256")
        XCTAssertEqual(slash24.networkClassText, "C")

        let slash31 = presentation("10.0.0.0/31")
        XCTAssertEqual(slash31.usableHostsText, "2")
        XCTAssertEqual(slash31.usableRangeText, "10.0.0.0 – 10.0.0.1")
        XCTAssertTrue(slash31.rangeNote.contains("/31"))
        XCTAssertTrue(slash31.rangeNote.lowercased().contains("no broadcast"))
        XCTAssertEqual(slash31.networkClassText, "A")

        let slash32 = presentation("10.0.0.5/32")
        XCTAssertEqual(slash32.usableHostsText, "1")
        XCTAssertEqual(slash32.usableRangeText, "10.0.0.5")
        XCTAssertTrue(slash32.rangeNote.contains("/32"))
        XCTAssertEqual(slash32.prefixText, "/32")
        XCTAssertEqual(slash32.networkClassText, "A")
    }

    func testInvalidInputHasNoStaleResultAndFullCopy() {
        let invalid = presentation("192.168.1.10 255.0.255.0")
        XCTAssertNil(invalid.result)
        XCTAssertEqual(invalid.cidrText, "—")
        XCTAssertEqual(invalid.usableRangeText, "—")
        XCTAssertEqual(invalid.totalAddressesText, "—")

        let longAddress = "255.255.255.255 255.255.255.255"
        let slash32 = presentation(longAddress)
        XCTAssertEqual(slash32.cidrText, "255.255.255.255/32")
        XCTAssertEqual(slash32.networkText, "255.255.255.255")
        XCTAssertTrue(slash32.usableRangeText.hasPrefix("255.255.255.255"))

        let copy = SubnetPresentation.copyText(for: SubnetCalculator.parse("0.0.0.0/0")!)
        XCTAssertTrue(copy.contains("Total addresses: 4294967296"))
        XCTAssertTrue(copy.contains("Prefix length: /0"))
        XCTAssertTrue(copy.contains("Hosts: 4294967294"))
    }

    @MainActor
    func testModelClearsOldResultOnEditAndReportsErrorOnCalculate() {
        let model = SubnetToolModel()
        model.calculate()
        XCTAssertEqual(model.result?.usableHosts, 254)
        model.input = "192.168.1.10/33"
        XCTAssertNil(model.result)
        XCTAssertNil(model.errorMessage)
        model.calculate()
        XCTAssertNil(model.result)
        XCTAssertNotNil(model.errorMessage)
        let presentation = SubnetPresentation(
            input: model.input, result: model.result, errorMessage: model.errorMessage)
        XCTAssertEqual(presentation.cidrText, "—")
    }

    @MainActor
    func testThisMacUsesInjectedInterfaceAndClearsResultWithoutNetwork() {
        let interface = SystemInterface(
            bsdName: "en0", displayName: "Wi-Fi", kind: .wifi, isUp: true, isRunning: true,
            isPrimary: true, macAddress: nil, mtu: 1500, linkSpeedMbps: nil,
            ipv4: [InterfaceAddress(family: "IPv4", address: "10.0.5.7", prefixLength: 24)],
            ipv6: [], rxBytes: 0, txBytes: 0, rxPackets: 0, txPackets: 0, rxErrors: 0,
            txErrors: 0, ssid: nil, bssid: nil, rssi: nil, security: nil, dnsServers: [],
            router: nil)
        let report = InterfacesReport(
            generatedAt: Date(), interfaces: [interface], primaryInterface: "en0",
            dnsServers: [], router: nil)
        let model = SubnetToolModel(interfaceReportProvider: { report })
        model.useCurrentNetwork()
        XCTAssertEqual(model.input, "10.0.5.7/24")
        XCTAssertEqual(model.result?.network.description, "10.0.5.0")
        XCTAssertEqual(model.result?.prefixLength, 24)
        XCTAssertNil(model.errorMessage)

        let offline = SubnetToolModel(interfaceReportProvider: { .empty })
        offline.input = "172.16.0.0/16"
        XCTAssertNotNil(offline.result)
        offline.useCurrentNetwork()
        XCTAssertNil(offline.result)
        XCTAssertNotNil(offline.errorMessage)
    }
}

final class NATPresentationTests: XCTestCase {
    private let local = STUNEndpoint(address: "192.168.1.20", port: 5000)
    private let serverA = STUNEndpoint(address: "stun.example", port: 3478)
    private let serverB = STUNEndpoint(address: "stun2.example", port: 3478)

    private func probe(
        _ id: String, server: STUNEndpoint, mapped: STUNEndpoint?, failure: String? = nil,
        milliseconds: Int? = 10
    ) -> NATProbe {
        NATProbe(
            id: id, server: server, mapped: mapped, milliseconds: milliseconds, failure: failure)
    }

    private func report(
        probes: [NATProbe], mapping: NATMappingBehaviour? = nil,
        filtering: NATFilteringBehaviour = .unknown
    ) -> NATReport {
        NATReport(
            localEndpoint: local, probes: probes,
            mapping: mapping ?? NATReport.mapping(for: probes), filtering: filtering)
    }

    func testCompletePartialAndUnavailableReportsStaySeparate() {
        let mapped = STUNEndpoint(address: "203.0.113.5", port: 54321)
        let complete = report(probes: [
            probe("a", server: serverA, mapped: mapped),
            probe("b", server: serverB, mapped: mapped),
        ])
        let completeView = NATReportPresentation(
            report: complete, isRunning: false, errorMessage: nil, selectedProbeID: nil)
        XCTAssertEqual(completeView.coverage, .complete)
        XCTAssertEqual(completeView.answeredCount, 2)
        XCTAssertEqual(completeView.totalCount, 2)
        XCTAssertEqual(completeView.coverageText, "Answered 2 of 2 probes")
        XCTAssertEqual(completeView.externalEndpointText, "203.0.113.5:54321")
        XCTAssertEqual(completeView.mappingText, NATMappingBehaviour.endpointIndependent.label)
        XCTAssertEqual(completeView.filteringText, NATFilteringBehaviour.unknown.label)
        XCTAssertEqual(completeView.portPreservedText, String(localized: "No"))
        XCTAssertEqual(completeView.verdictTitle, NATVerdict.cone.title)
        XCTAssertFalse(completeView.coverageNote.isEmpty)
        XCTAssertFalse(completeView.filteringNote.isEmpty)
        XCTAssertFalse(completeView.observationNote.isEmpty)

        let partial = report(probes: [
            probe("a", server: serverA, mapped: mapped),
            probe("b", server: serverB, mapped: nil, failure: "timeout"),
        ])
        let partialView = NATReportPresentation(
            report: partial, isRunning: false, errorMessage: nil, selectedProbeID: nil)
        XCTAssertEqual(partialView.coverage, .partial)
        XCTAssertEqual(partialView.answeredCount, 1)
        XCTAssertEqual(partialView.totalCount, 2)
        XCTAssertEqual(partialView.unavailableCount, 1)
        XCTAssertEqual(partialView.externalEndpointText, "203.0.113.5:54321")
        XCTAssertEqual(partialView.mapping, .unknown)
        XCTAssertEqual(partialView.mappingText, NATMappingBehaviour.unknown.label)
        XCTAssertEqual(partialView.verdictTitle, NATVerdict.unknown.title)

        let blocked = report(probes: [
            probe("a", server: serverA, mapped: nil, failure: "timeout", milliseconds: nil),
            probe("b", server: serverB, mapped: nil, failure: "unreachable", milliseconds: nil),
        ])
        let blockedView = NATReportPresentation(
            report: blocked, isRunning: false, errorMessage: nil, selectedProbeID: nil)
        XCTAssertEqual(blockedView.coverage, .unavailable)
        XCTAssertEqual(blockedView.answeredCount, 0)
        XCTAssertEqual(blockedView.unavailableCount, 2)
        XCTAssertEqual(blockedView.externalEndpointText, String(localized: "Unknown (no reply)"))
        XCTAssertEqual(blockedView.portPreservedText, String(localized: "Unknown"))
        XCTAssertEqual(blockedView.mappingText, String(localized: "Unknown"))
        XCTAssertEqual(blockedView.verdictTitle, NATVerdict.blocked.title)
        XCTAssertNil(blocked.externalEndpoint)
    }

    func testUnknownValuesAndSelectionStayUncertainAndScoped() {
        let mapped = STUNEndpoint(address: "203.0.113.5", port: 5000)
        let unknown = report(
            probes: [
                probe("a", server: serverA, mapped: mapped),
                probe("b", server: serverB, mapped: mapped),
            ], mapping: .unknown, filtering: .unknown)
        let presentation = NATReportPresentation(
            report: unknown, isRunning: false, errorMessage: nil, selectedProbeID: "a|stun.example:3478")
        XCTAssertEqual(unknown.verdict, .unknown)
        XCTAssertEqual(unknown.portPreserved, true)
        XCTAssertEqual(presentation.coverage, .complete)
        XCTAssertEqual(presentation.mappingText, NATMappingBehaviour.unknown.label)
        XCTAssertEqual(presentation.filteringText, NATFilteringBehaviour.unknown.label)
        XCTAssertEqual(presentation.selectedProbe?.id, "a")
        XCTAssertEqual(presentation.selectedRowID, "a|stun.example:3478")

        let wrongServer = NATReportPresentation(
            report: unknown, isRunning: false, errorMessage: nil, selectedProbeID: "a|other:3478")
        XCTAssertNil(wrongServer.selectedRowID)
        XCTAssertNil(wrongServer.selectedProbe)

        let rows = presentation.probeRows
        XCTAssertEqual(rows.map(\.id), ["a|stun.example:3478", "b|stun2.example:3478"])
        XCTAssertEqual(Set(rows.map(\.id)).count, 2)

        let reportCopy = NATReportPresentation.copyText(
            report: unknown, selectedProbeID: nil, scope: .report)
        XCTAssertTrue(reportCopy.contains("LanFi NAT test"))
        XCTAssertTrue(reportCopy.contains("Answered 2 of 2 probes"))
        XCTAssertTrue(reportCopy.contains("stun.example:3478"))
        XCTAssertTrue(reportCopy.contains("stun2.example:3478"))
        XCTAssertTrue(reportCopy.contains("Filtering:"))

        let probesCopy = NATReportPresentation.copyText(
            report: unknown, selectedProbeID: nil, scope: .probes)
        XCTAssertFalse(probesCopy.contains("LanFi NAT test"))
        XCTAssertTrue(probesCopy.contains("stun.example:3478"))
        XCTAssertTrue(probesCopy.contains("stun2.example:3478"))

        let selectedCopy = NATReportPresentation.copyText(
            report: unknown, selectedProbeID: "a|stun.example:3478",
            scope: .selected("a|stun.example:3478"))
        XCTAssertEqual(selectedCopy.split(separator: "\n").count, 1)
        XCTAssertTrue(selectedCopy.contains("stun.example:3478"))
        XCTAssertFalse(selectedCopy.contains("stun2.example:3478"))

        XCTAssertEqual(
            NATReportPresentation.copyText(
                report: unknown, selectedProbeID: "missing", scope: .selected("missing")), "")
    }
}
