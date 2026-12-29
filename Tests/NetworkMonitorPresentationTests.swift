import XCTest
import LanFiCore

final class NetworkMonitorPresentationTests: XCTestCase {
    private let reference = Date(timeIntervalSince1970: 1_800_000_000)
    private let fixed = Date(timeIntervalSince1970: 1_790_000_000)

    func testFailedReadKeepsPreviousDataAndEmptyOnlyAfterSuccess() {
        var state = NetworkMonitorLoadState()
        XCTAssertFalse(state.hasLoaded)
        XCTAssertFalse(state.showsEmptyResult)

        state.begin(source: "route table")
        XCTAssertTrue(state.showsInitialProgress)
        XCTAssertFalse(state.showsEmptyResult)

        state.succeed(at: fixed, source: "route table", isEmpty: false)
        XCTAssertTrue(state.hasLoaded)
        XCTAssertEqual(state.lastSuccessAt, fixed)
        XCTAssertFalse(state.showsEmptyResult)

        state.begin(source: "route table")
        state.fail("permission denied")
        XCTAssertTrue(state.showsError)
        XCTAssertEqual(state.errorMessage, "permission denied")
        XCTAssertEqual(state.lastSuccessAt, fixed)
        XCTAssertFalse(state.showsEmptyResult)
        XCTAssertFalse(state.showsInitialProgress)

        state.succeed(at: fixed, source: "route table", isEmpty: true)
        XCTAssertTrue(state.showsEmptyResult)
        XCTAssertNil(state.errorMessage)
    }

    func testLeaseHealthIsMeasuredAgainstLedgerReadTimeNotNow() {
        func health(_ expiry: Date?, _ seconds: UInt32? = nil) -> DHCPLeaseHealth {
            DHCPLeasePresentation(lease: lease(expiry: expiry, seconds: seconds), at: reference)
                .health
        }
        XCTAssertEqual(health(reference.addingTimeInterval(3600)), .active)
        XCTAssertEqual(health(reference.addingTimeInterval(300)), .expiring)
        XCTAssertEqual(health(reference.addingTimeInterval(-1)), .expired)
        XCTAssertEqual(health(reference.addingTimeInterval(-86_400)), .expired)
        XCTAssertEqual(health(nil, UInt32.max), .infinite)
        XCTAssertEqual(health(nil, 7200), .active)
        XCTAssertEqual(health(nil, nil), .unknown)

        let missing = DHCPLeasePresentation(lease: lease(expiry: nil, seconds: nil), at: reference)
        XCTAssertEqual(missing.offeredDNSText, "not supplied")
        XCTAssertEqual(missing.serviceDNSText, "not set")
    }

    func testRouterOutcomeSeparatesNoResponsePartialAndResponded() {
        XCTAssertEqual(
            RouterServicesOutcome(report: routerReport(kinds: [.upnpFound, .natPMPFound])),
            .responded)
        XCTAssertEqual(
            RouterServicesOutcome(report: routerReport(kinds: [.upnpFound, .pcpNotFound])),
            .partial)
        XCTAssertEqual(
            RouterServicesOutcome(report: routerReport(kinds: [.upnpNotFound, .natPMPNotFound])),
            .noneResponded)
        XCTAssertEqual(
            RouterServicesOutcome(report: routerReport(kinds: [.mappingAuth])), .unknown)
    }

    func testBonjourOutcomeDoesNotReportDeniedOrFailedAsEmpty() {
        XCTAssertEqual(
            BonjourAuditOutcome(report: bonjourReport(services: [], kinds: [.permissionDenied])),
            .permissionDenied)
        XCTAssertEqual(
            BonjourAuditOutcome(report: bonjourReport(services: [], kinds: [.unavailable])),
            .failed)
        XCTAssertEqual(
            BonjourAuditOutcome(report: bonjourReport(services: [], kinds: [.empty])),
            .empty)
        XCTAssertEqual(
            BonjourAuditOutcome(report: bonjourReport(services: [bonjourService()], kinds: [.observed])),
            .observed)
    }

    func testStackUnknownDeltaAndCounterResetAreDistinct() {
        let unknown = StackSamplePresentation(
            report: stackReport(ipMeasured: false, resets: 0))
        XCTAssertFalse(unknown.hasMeasuredDelta)
        XCTAssertEqual(unknown.deltaStateLabel, "Delta unknown")

        let reset = StackSamplePresentation(report: stackReport(ipMeasured: true, resets: 2))
        XCTAssertTrue(reset.hasMeasuredDelta)
        XCTAssertTrue(reset.hadCounterReset)
        XCTAssertEqual(reset.deltaStateLabel, "Counter reset in window")

        let normal = StackSamplePresentation(report: stackReport(ipMeasured: true, resets: 0))
        XCTAssertFalse(normal.hadCounterReset)
        XCTAssertEqual(normal.deltaStateLabel, "Delta over interval")
    }

    func testNeighborsWithSameAddressOnTwoInterfacesStaySeparate() {
        let first = neighbor(ip: "fe80::1", interface: "en0")
        let second = neighbor(ip: "fe80::1", interface: "utun3")
        let noInterface = neighbor(ip: "192.168.1.9", interface: nil)
        let report = NeighborTableAuditAnalyzer.report(
            ipv4: [noInterface], ipv6: [first, second], at: reference)
        let groups = NeighborTablePresentation.groups(for: report)
        XCTAssertEqual(groups.map(\.interface), ["en0", "utun3", "—"])
        XCTAssertEqual(groups.first(where: { $0.interface == "en0" })?.entries.first?.ip, "fe80::1")
        XCTAssertEqual(groups.first(where: { $0.interface == "utun3" })?.entries.first?.ip, "fe80::1")
    }

    @MainActor
    func testLateRouteRefreshCannotReplaceANewerResult() async {
        let gate = Gate()
        let counter = StepCounter()
        let model = NetworkMonitorModel(
            readRoutes: {
                if counter.next() == 1 {
                    await gate.wait()
                    return [self.route("old.example")]
                }
                return [self.route("new.example")]
            },
            now: { [fixed] in fixed }
        )
        let first = Task { await model.loadRoutes() }
        while counter.value < 1 { await Task.yield() }
        let second = Task { await model.loadRoutes() }
        while model.routesState.phase != .loaded { await Task.yield() }
        XCTAssertEqual(model.routes.first?.destination, "new.example")
        await gate.open()
        await first.value
        await second.value
        XCTAssertEqual(model.routes.first?.destination, "new.example")
        XCTAssertEqual(model.routesState.lastSuccessAt, fixed)
        XCTAssertFalse(model.routesState.showsError)
    }

    @MainActor
    func testFailedRouteRefreshKeepsOldRoutesAndDate() async {
        let counter = StepCounter()
        let model = NetworkMonitorModel(
            readRoutes: {
                if counter.next() == 1 { return [self.route("old.example")] }
                throw RouteTableError.unavailable
            },
            now: { [fixed] in fixed }
        )
        await model.loadRoutes()
        XCTAssertEqual(model.routes.first?.destination, "old.example")
        await model.loadRoutes()
        XCTAssertEqual(model.routes.first?.destination, "old.example")
        XCTAssertEqual(model.routesState.phase, .failed)
        XCTAssertEqual(model.routesState.lastSuccessAt, fixed)
        XCTAssertFalse(model.routesState.showsEmptyResult)
        XCTAssertNotNil(model.routesState.errorMessage)
    }

    @MainActor
    func testEmptyRouteReadReplacesOldRoutesAndBecomesExplicitEmpty() async {
        let counter = StepCounter()
        let model = NetworkMonitorModel(
            readRoutes: {
                if counter.next() == 1 { return [self.route("old.example")] }
                return []
            },
            now: { [fixed] in fixed }
        )
        await model.loadRoutes()
        await model.loadRoutes()
        XCTAssertTrue(model.routes.isEmpty)
        XCTAssertTrue(model.routesState.showsEmptyResult)
        let text = model.reportText(for: .routes, interfaces: .empty, traffic: .empty) ?? ""
        XCTAssertTrue(text.contains("No routes returned by the last successful read."))
    }

    @MainActor
    func testConfigurationStoreFailureIsAnErrorNotAnEmptyLedger() async {
        let model = NetworkMonitorModel(
            readLedger: { .empty },
            readIPv6: { self.emptyIPv6Report() },
            now: { [fixed] in fixed }
        )
        await model.loadConfiguration()
        XCTAssertEqual(model.configurationState.phase, .failed)
        XCTAssertNil(model.ledger)
        XCTAssertNil(model.configurationState.lastSuccessAt)
        XCTAssertNotNil(model.configurationState.errorMessage)
    }

    @MainActor
    func testMTUResultKeepsTheTestedTargetWhenTheFieldChanges() async {
        let gate = Gate()
        let model = NetworkMonitorModel(
            testMTU: { host in
                await gate.wait()
                return self.mtuReport(host: host)
            },
            now: { [fixed] in fixed }
        )
        model.mtuTarget = "first.example"
        let run = Task { await model.runMTUTest() }
        while model.mtuState.phase != .loading { await Task.yield() }
        model.mtuTarget = "second.example"
        await gate.open()
        await run.value
        XCTAssertEqual(model.mtuTestedTarget, "first.example")
        XCTAssertEqual(model.mtuReport?.environment.targetHost, "first.example")
        XCTAssertTrue(model.mtuState.source?.contains("first.example") == true)
        XCTAssertEqual(model.mtuTarget, "second.example")
    }

    @MainActor
    func testReportContainsOnlyTheActiveTabData() async {
        let proxy = ProxyAuditAnalyzer.report(
            settings: ProxySettings.empty, at: reference)
        let bonjour = bonjourReport(services: [bonjourService()], kinds: [.observed])
        let model = NetworkMonitorModel(
            readRoutes: { [self.route("only-route.example")] },
            readProxy: { proxy },
            runBonjour: { bonjour },
            now: { [fixed] in fixed }
        )
        await model.loadRoutes()
        await model.loadProxy()
        await model.runBonjourCheck()

        let routesText = model.reportText(for: .routes, interfaces: .empty, traffic: .empty) ?? ""
        XCTAssertTrue(routesText.hasPrefix("LanFi Routes"))
        XCTAssertTrue(routesText.contains("only-route.example"))
        XCTAssertFalse(routesText.contains("Bonjour services"))
        XCTAssertFalse(routesText.contains("Printer"))

        let bonjourText =
            model.reportText(for: .bonjour, interfaces: .empty, traffic: .empty) ?? ""
        XCTAssertTrue(bonjourText.hasPrefix("LanFi Bonjour services"))
        XCTAssertTrue(bonjourText.contains("Printer"))
        XCTAssertFalse(bonjourText.contains("only-route.example"))

        let proxyText = model.reportText(for: .path, interfaces: .empty, traffic: .empty) ?? ""
        XCTAssertTrue(proxyText.hasPrefix("LanFi Proxy & MTU"))
        XCTAssertTrue(proxyText.contains("Source: SystemConfiguration"))
        XCTAssertFalse(proxyText.contains("only-route.example"))

        let overview = model.reportText(for: .overview, interfaces: .empty, traffic: .empty) ?? ""
        XCTAssertTrue(overview.contains("Overview"))
        XCTAssertTrue(overview.contains("Data usage"))
    }

    // MARK: - Fixtures

    private func route(_ destination: String) -> NetworkRoute {
        NetworkRoute(
            destination: destination, gateway: "192.168.1.1", flags: "UGSc", interface: "en0",
            expire: nil)
    }

    private func lease(expiry: Date?, seconds: UInt32?) -> DHCPLeaseSnapshot {
        DHCPLeaseSnapshot(
            serviceID: "service-1", serviceName: "Wi-Fi", interfaceName: "en0",
            isPrimaryIPv4: true,
            leaseStart: expiry == nil ? nil : reference.addingTimeInterval(-3600),
            leaseExpiry: expiry, leaseSeconds: seconds, serverID: "192.168.1.1",
            offeredDNSServers: [], offeredDomainName: nil, offeredSearchDomains: [],
            stateDNSServers: [], manualDNSServers: [], stateSearchDomains: [],
            supplementalMatchDomains: [], supplementalDNSServers: [])
    }

    private func routerReport(kinds: [RouterServicesFinding.Kind]) -> RouterServicesReport {
        RouterServicesReport(
            generatedAt: reference,
            interfaceNames: ["en0"],
            gateway: "192.168.1.1",
            igd: nil,
            natPMP: NATPMPResult(
                gateway: "192.168.1.1", responded: false, externalIPv4: nil, resultCode: nil,
                error: nil),
            pcp: PCPResult(
                gateway: "192.168.1.1", responded: false, epoch: nil, resultCode: nil, error: nil),
            findings: kinds.map {
                RouterServicesFinding(kind: $0, text: $0.rawValue)
            })
    }

    private func bonjourService() -> BonjourServiceObservation {
        BonjourServiceObservation(
            name: "Printer", type: "_ipp._tcp", domain: "local.", interfaces: ["en0"],
            txt: ["note": "test"])
    }

    private func bonjourReport(
        services: [BonjourServiceObservation], kinds: [BonjourServiceFinding.Kind]
    ) -> BonjourServiceAuditReport {
        BonjourServiceAuditReport(
            generatedAt: reference, duration: 2.5, services: services,
            findings: kinds.map { BonjourServiceFinding(kind: $0, text: $0.rawValue) })
    }

    private func stackReport(ipMeasured: Bool, resets: Int) -> TCPIPStackAuditReport {
        let delta = TCPIPStackDelta(
            ipReceived: 0, ipSent: 0, ipBadHeaderChecksums: 0, ipOutputDrops: 0, ipNoRoute: 0,
            ip6Received: 0, ip6Sent: 0, ip6BadHeaderChecksums: 0, udpReceived: 0, udpSent: 0,
            udpBadChecksum: 0, udpNoSocket: 0, udpFullBuffer: 0, icmp6BadChecksum: 0,
            icmp6RateLimited: 0, interfaceInputErrors: 0, interfaceOutputErrors: 0,
            interfaceCollisions: 0, interfaceDrops: 0, mbufDenied: 0, mbufInUse: nil,
            counterResets: resets)
        return TCPIPStackAuditReport(
            baselineAt: reference, currentAt: reference.addingTimeInterval(5),
            interfaceName: "en0", ipMeasured: ipMeasured, ip6Measured: false, udpMeasured: false,
            icmp6Measured: false, delta: delta, findings: [])
    }

    private func neighbor(ip: String, interface: String?) -> NeighborEntry {
        NeighborEntry(
            family: .ipv6, ip: ip, mac: "aa:bb:cc:dd:ee:ff", interface: interface,
            state: "REACHABLE", isIncomplete: false, isPermanent: false)
    }

    private func emptyIPv6Report() -> IPv6RealityReport {
        IPv6RealityReport(
            interfaces: [], defaultRoutes: [], dnsServers: [], routeTableReadable: true,
            interfacesReadable: true, findings: [])
    }

    private func mtuReport(host: String) -> PathMTUReport {
        PathMTUReport(
            testedAt: reference,
            environment: PathMTUEnvironment(
                targetHost: host, targetIPv4: "192.0.2.1", interfaceName: "en0", localMTU: 1500),
            probes: [
                PathMTUProbeResult(
                    packetSize: 1500, payloadSize: 1472, kind: .reply, routerMTU: nil, detail: nil)
            ],
            findings: [])
    }
}

private final class StepCounter: @unchecked Sendable {
    private let lock = NSLock()
    private var valueStorage = 0

    var value: Int {
        lock.lock()
        defer { lock.unlock() }
        return valueStorage
    }

    func next() -> Int {
        lock.lock()
        defer { lock.unlock() }
        valueStorage += 1
        return valueStorage
    }
}

private actor Gate {
    private var isOpen = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        if isOpen { return }
        await withCheckedContinuation { continuation in
            waiters.append(continuation)
        }
    }

    func open() {
        isOpen = true
        let pending = waiters
        waiters.removeAll()
        for waiter in pending { waiter.resume() }
    }
}
