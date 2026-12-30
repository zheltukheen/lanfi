import Foundation
import XCTest
import LanFiCore

final class DNSResolverSwitchTests: XCTestCase {
    func testServicesSkipTheHeaderAndDisabledEntries() {
        let output = """
            An asterisk (*) denotes that a network service is disabled.
            Wi-Fi
            *Thunderbolt Bridge
            Ethernet

            """
        XCTAssertEqual(DNSResolverSwitch.services(from: output), ["Wi-Fi", "Ethernet"])
    }

    func testServersParseAddressesAndDHCP() {
        XCTAssertEqual(
            DNSResolverSwitch.servers(from: "1.1.1.1\n1.0.0.1\n"), ["1.1.1.1", "1.0.0.1"])
        XCTAssertEqual(
            DNSResolverSwitch.servers(
                from: "There aren't any DNS Servers set on Wi-Fi.\n"), [])
        XCTAssertEqual(DNSResolverSwitch.servers(from: ""), [])
        XCTAssertEqual(DNSResolverSwitch.servers(from: "not-an-address"), [])
        XCTAssertEqual(
            DNSResolverSwitch.servers(from: "2606:4700:4700::1111"), ["2606:4700:4700::1111"])
    }

    func testValidationRejectsEmptyHostnamesAndTooManyServers() {
        XCTAssertNotNil(DNSResolverSwitch.validate([]))
        XCTAssertNotNil(DNSResolverSwitch.validate(["dns.example.com"]))
        XCTAssertNotNil(
            DNSResolverSwitch.validate(["1.1.1.1", "1.0.0.1", "8.8.8.8", "9.9.9.9"]))
        XCTAssertNil(DNSResolverSwitch.validate(["1.1.1.1", "1.0.0.1"]))
    }

    func testCommandsQuoteTheServiceAndUseEmptyForDHCP() {
        let set = DNSResolverSwitch.setCommand(
            service: "Wi-Fi", servers: ["1.1.1.1", "1.0.0.1"])
        XCTAssertEqual(
            set, "networksetup -setdnsservers 'Wi-Fi' '1.1.1.1' '1.0.0.1'")
        XCTAssertEqual(
            DNSResolverSwitch.setCommand(service: "Wi-Fi", servers: []),
            "networksetup -setdnsservers 'Wi-Fi' 'Empty'")
        XCTAssertEqual(
            DNSResolverSwitch.authorizedScript(service: "Wi-Fi", servers: []),
            "networksetup -setdnsservers 'Wi-Fi' 'Empty' && dscacheutil -flushcache && killall -HUP mDNSResponder"
        )
    }

    func testPlanSummaryNeverClaimsSilence() {
        let plan = DNSResolverPlan(
            service: "Wi-Fi", currentServers: [], newServers: ["1.1.1.1"],
            resolverName: "Cloudflare 1.1.1.1")
        XCTAssertFalse(plan.isRevertToAutomatic)
        XCTAssertTrue(plan.summary.contains("Cloudflare"))
        XCTAssertFalse(plan.isNoOp)
        let revert = DNSResolverPlan(
            service: "Wi-Fi", currentServers: ["1.1.1.1"], newServers: [],
            resolverName: "previous")
        XCTAssertTrue(revert.isRevertToAutomatic)
        XCTAssertFalse(revert.isNoOp)
    }

    func testBackupRoundTripsAndDistinguishesDHCP() throws {
        let backup = DNSResolverBackup(
            service: "Wi-Fi", servers: [], savedAt: Date(timeIntervalSince1970: 0))
        XCTAssertTrue(backup.isAutomatic)
        let data = try JSONEncoder().encode(backup)
        let decoded = try JSONDecoder().decode(DNSResolverBackup.self, from: data)
        XCTAssertEqual(decoded, backup)
    }

    func testBenchmarkResolversMapToServers() {
        XCTAssertEqual(DNSBenchmarkResolver.cloudflare.switchServers, ["1.1.1.1", "1.0.0.1"])
        XCTAssertEqual(DNSBenchmarkResolver.google.switchServers, ["8.8.8.8", "8.8.4.4"])
        XCTAssertEqual(
            DNSBenchmarkResolver.quad9.switchServers, ["9.9.9.9", "149.112.112.112"])
        XCTAssertTrue(DNSBenchmarkResolver.system.switchServers.isEmpty)
        XCTAssertFalse(DNSBenchmarkResolver.system.canSwitch)
    }
}

@MainActor
final class DNSResolverSwitchModelTests: XCTestCase {
    func testOlderServiceReplyCannotUnlockNewSelectionOrReuseOldPreview() async {
        let service = FakeResolverSwitchService(current: ["A": ["192.0.2.1"]])
        let model = DNSResolverSwitchModel(service: service)
        await model.load()
        model.prepare(servers: ["192.0.2.9"], name: "Preview")
        XCTAssertNotNil(model.pendingPlan)
        let (requests, pending) = AsyncStream<CheckedContinuation<[String], Never>>.makeStream()
        var iterator = requests.makeAsyncIterator()
        service.pendingReads = pending
        let first = Task { await model.selectService("B") }
        let b = await iterator.next()
        let second = Task { await model.selectService("C") }
        let c = await iterator.next()
        b?.resume(returning: ["192.0.2.2"])
        await first.value
        XCTAssertTrue(model.isWorking)
        XCTAssertNil(model.pendingPlan)
        model.prepare(servers: ["192.0.2.9"], name: "Preview")
        XCTAssertNil(model.pendingPlan)
        c?.resume(returning: ["192.0.2.3"])
        await second.value
        XCTAssertFalse(model.isWorking)
        XCTAssertEqual(model.selectedService, "C")
        XCTAssertEqual(model.currentServers, ["192.0.2.3"])
        XCTAssertEqual(service.applyCalls, 0)
    }

    func testCancelClosesThePreviewWithoutChangingAnything() async {
        let service = FakeResolverSwitchService(current: ["Wi-Fi": []])
        let model = DNSResolverSwitchModel(service: service)
        await model.load()

        model.prepare(servers: ["1.1.1.1", "1.0.0.1"], name: "Cloudflare")
        XCTAssertEqual(model.stage, .preview(model.pendingPlan!))
        XCTAssertNotNil(model.pendingPlan)

        model.cancel()
        XCTAssertNil(model.pendingPlan)
        XCTAssertEqual(model.stage, .cancelled)
        XCTAssertNil(model.message)
        XCTAssertNil(model.errorMessage)
        XCTAssertEqual(service.applyCalls, 0)
        XCTAssertEqual(model.currentServers, [])
    }

    func testNoOpPlanNeverCallsTheSystemOrAsksForAuthorization() async {
        let service = FakeResolverSwitchService(current: ["Wi-Fi": ["1.1.1.1", "1.0.0.1"]])
        let model = DNSResolverSwitchModel(service: service)
        await model.load()

        model.prepare(servers: ["1.1.1.1", "1.0.0.1"], name: "Cloudflare")
        await model.apply()

        XCTAssertEqual(service.applyCalls, 0)
        XCTAssertEqual(service.currentReadCalls, 1, "only the initial load read the servers")
        guard case .noChange(let plan) = model.stage else {
            return XCTFail("expected a no-change stage, got \(model.stage)")
        }
        XCTAssertTrue(plan.isNoOp)
        XCTAssertTrue(model.message?.contains("already uses") == true)
        XCTAssertNil(model.errorMessage)
        XCTAssertNil(model.pendingPlan)
    }

    func testValidPlanShowsTheServersReadBackFromTheSystem() async {
        let service = FakeResolverSwitchService(current: ["Wi-Fi": []])
        // The system ends up with a different list than the plan; the model
        // must show what was read back, not the requested servers.
        service.applyResultServers = ["192.0.2.53"]
        let model = DNSResolverSwitchModel(service: service)
        await model.load()

        model.prepare(servers: ["1.1.1.1", "1.0.0.1"], name: "Cloudflare")
        await model.apply()

        XCTAssertEqual(service.applyCalls, 1)
        guard case .applied(let plan) = model.stage else {
            return XCTFail("expected an applied stage, got \(model.stage)")
        }
        XCTAssertEqual(plan.newServers, ["1.1.1.1", "1.0.0.1"])
        XCTAssertEqual(model.currentServers, ["192.0.2.53"])
        XCTAssertNil(model.errorMessage)
        XCTAssertNil(model.pendingPlan)
        XCTAssertNotNil(model.message)
    }

    func testRefusedChangeKeepsServersAndReportsFailure() async {
        let service = FakeResolverSwitchService(current: ["Wi-Fi": []])
        service.applyError = DNSResolverSwitchService.SwitchError.commandFailed("not permitted")
        let model = DNSResolverSwitchModel(service: service)
        await model.load()

        model.prepare(servers: ["1.1.1.1"], name: "Cloudflare")
        await model.apply()

        XCTAssertEqual(service.applyCalls, 1)
        guard case .failed(let reason) = model.stage else {
            return XCTFail("expected a failed stage, got \(model.stage)")
        }
        XCTAssertEqual(reason, "not permitted")
        XCTAssertEqual(model.errorMessage, "not permitted")
        XCTAssertNil(model.message)
        XCTAssertNil(model.pendingPlan)
        XCTAssertEqual(model.currentServers, [])
    }

    func testCancelledAuthorizationIsNotReportedAsASwitch() async {
        let service = FakeResolverSwitchService(current: ["Wi-Fi": []])
        service.applyError = DNSResolverSwitchService.SwitchError.authorizationCancelled
        let model = DNSResolverSwitchModel(service: service)
        await model.load()

        model.prepare(servers: ["1.1.1.1"], name: "Cloudflare")
        await model.apply()

        XCTAssertEqual(model.stage, .cancelled)
        XCTAssertNil(model.message)
        XCTAssertTrue(model.errorMessage?.contains("cancelled") == true)
        XCTAssertEqual(model.currentServers, [])
        XCTAssertNil(model.pendingPlan)
    }

    func testFailedReadBackDoesNotAssumeThePlannedServers() async {
        let service = FakeResolverSwitchService(current: ["Wi-Fi": []])
        service.applyResultServers = ["192.0.2.53"]
        let model = DNSResolverSwitchModel(service: service)
        await model.load()
        service.failCurrentServers = true

        model.prepare(servers: ["1.1.1.1", "1.0.0.1"], name: "Cloudflare")
        await model.apply()

        XCTAssertEqual(service.applyCalls, 1)
        XCTAssertEqual(model.currentServers, [], "planned servers are not read-back confirmation")
        XCTAssertTrue(model.errorMessage?.contains("could not be read back") == true)
        guard case .applied = model.stage else {
            return XCTFail("the change itself succeeded: \(model.stage)")
        }
    }

    func testFailedRestoreClosesPreviewAndAllowsRetry() async {
        let service = FakeResolverSwitchService(current: ["Wi-Fi": ["1.1.1.1"]])
        service.backupValue = DNSResolverBackup(service: "Wi-Fi", servers: [], savedAt: Date())
        let model = DNSResolverSwitchModel(service: service)
        await model.load()
        service.revertError = DNSResolverSwitchService.SwitchError.commandFailed("denied")
        await model.prepareRevert()
        await model.apply()
        XCTAssertNil(model.pendingPlan)
        XCTAssertFalse(model.pendingApply)
        XCTAssertNotNil(model.errorMessage)
        XCTAssertNotNil(model.backup)
        service.revertError = nil
        await model.prepareRevert()
        await model.apply()
        XCTAssertNil(model.backup)
        XCTAssertEqual(service.revertCalls, 2)
    }

    func testRevertRestoresTheBackupAndReadsBackTheServers() async {
        let service = FakeResolverSwitchService(current: ["Ethernet": ["192.0.2.1"], "Wi-Fi": ["1.1.1.1"]])
        service.backupValue = DNSResolverBackup(
            service: "Wi-Fi", servers: [], savedAt: Date(timeIntervalSince1970: 0))
        let model = DNSResolverSwitchModel(service: service)
        await model.load()
        service.revertResultServers = []

        XCTAssertEqual(model.selectedService, "Ethernet")
        await model.prepareRevert()
        XCTAssertEqual(model.pendingPlan?.service, "Wi-Fi")
        XCTAssertEqual(model.pendingPlan?.currentServers, ["1.1.1.1"])
        await model.apply()
        XCTAssertEqual(service.applyCalls, 0)

        XCTAssertEqual(service.revertCalls, 1)
        XCTAssertEqual(model.currentServers, [])
        XCTAssertEqual(model.selectedService, "Wi-Fi")
        XCTAssertNil(service.backupValue)
        guard case .applied(let plan) = model.stage else {
            return XCTFail("expected an applied revert stage, got \(model.stage)")
        }
        XCTAssertTrue(plan.isRevertToAutomatic)
        XCTAssertNil(model.pendingPlan)
    }
}

private final class FakeResolverSwitchService: DNSResolverSwitching, @unchecked Sendable {
    private let lock = NSLock()
    private var serversByService: [String: [String]]
    private var servicesList: [String]
    var backupValue: DNSResolverBackup?
    var applyError: Error?
    var revertError: Error?
    var applyResultServers: [String]?
    var revertResultServers: [String]?
    var pendingReads: AsyncStream<CheckedContinuation<[String], Never>>.Continuation?
    var failCurrentServers = false
    private(set) var applyCalls = 0
    private(set) var revertCalls = 0
    private(set) var currentReadCalls = 0

    init(current: [String: [String]]) {
        serversByService = current
        servicesList = current.keys.sorted()
    }

    func services() async throws -> [String] {
        lock.lock()
        defer { lock.unlock() }
        return servicesList
    }

    func currentServers(service: String) async throws -> [String] {
        if let pendingReads {
            return await withCheckedContinuation { pendingReads.yield($0) }
        }
        lock.lock()
        defer { lock.unlock() }
        currentReadCalls += 1
        if failCurrentServers {
            throw DNSResolverSwitchService.SwitchError.commandFailed("read-back failed")
        }
        return serversByService[service] ?? []
    }

    func backup() -> DNSResolverBackup? {
        lock.lock()
        defer { lock.unlock() }
        return backupValue
    }

    func apply(_ plan: DNSResolverPlan) async throws {
        lock.lock()
        defer { lock.unlock() }
        applyCalls += 1
        if let applyError { throw applyError }
        if let applyResultServers {
            serversByService[plan.service] = applyResultServers
        } else {
            serversByService[plan.service] = plan.newServers
        }
        backupValue = DNSResolverBackup(
            service: plan.service, servers: plan.currentServers, savedAt: Date())
    }

    func revert() async throws -> DNSResolverPlan {
        lock.lock()
        defer { lock.unlock() }
        revertCalls += 1
        if let revertError { throw revertError }
        guard let backupValue else {
            throw DNSResolverSwitchService.SwitchError.commandFailed("nothing to revert")
        }
        let service = backupValue.service
        let current = serversByService[service] ?? []
        if let revertResultServers {
            serversByService[service] = revertResultServers
        } else {
            serversByService[service] = backupValue.servers
        }
        self.backupValue = nil
        return DNSResolverPlan(
            service: service, currentServers: current, newServers: backupValue.servers,
            resolverName: "previous")
    }
}
