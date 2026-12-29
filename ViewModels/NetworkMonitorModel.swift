import Foundation
import LanFiCore
import SwiftUI

/// State and actions of the eight Network Monitor tabs. Every read has its own
/// generation token: a late answer from an older refresh never replaces a newer
/// one. Failures keep the previous successful value and its date, and an empty
/// list is shown only after a read that succeeded.
@MainActor
final class NetworkMonitorModel: ObservableObject {
    @Published private(set) var routesState = NetworkMonitorLoadState()
    @Published private(set) var routes: [NetworkRoute] = []
    @Published private(set) var routeChangeLog = RouteTableChangeLog()

    @Published private(set) var configurationState = NetworkMonitorLoadState()
    @Published private(set) var ledger: DHCPDNSLedger?
    @Published private(set) var ipv6Report: IPv6RealityReport?
    @Published private(set) var dhcpAuditState = NetworkMonitorLoadState()
    @Published private(set) var dhcpAuditReport: DHCPConfigurationAuditReport?
    @Published private(set) var dhcpAuditInterface: String?

    @Published private(set) var proxyState = NetworkMonitorLoadState()
    @Published private(set) var proxyReport: ProxyAuditReport?
    @Published var mtuTarget = "1.1.1.1"
    @Published private(set) var mtuState = NetworkMonitorLoadState()
    @Published private(set) var mtuReport: PathMTUReport?
    @Published private(set) var mtuTestedTarget: String?

    @Published private(set) var routerState = NetworkMonitorLoadState()
    @Published private(set) var routerReport: RouterServicesReport?
    @Published private(set) var bonjourState = NetworkMonitorLoadState()
    @Published private(set) var bonjourReport: BonjourServiceAuditReport?
    @Published private(set) var stackState = NetworkMonitorLoadState()
    @Published private(set) var stackReport: TCPIPStackAuditReport?
    @Published private(set) var neighborsState = NetworkMonitorLoadState()
    @Published private(set) var neighborReport: NeighborTableAuditReport?

    typealias RoutesReader = () async throws -> [NetworkRoute]
    typealias LedgerReader = () async throws -> DHCPDNSLedger
    typealias IPv6Reader = () async throws -> IPv6RealityReport
    typealias DHCPAuditRunner = (String) async throws -> DHCPConfigurationAuditReport
    typealias ProxyReader = () async throws -> ProxyAuditReport
    typealias MTURunner = (String) async throws -> PathMTUReport
    typealias RouterRunner = () async throws -> RouterServicesReport
    typealias BonjourRunner = () async throws -> BonjourServiceAuditReport
    typealias StackSampler = () async throws -> TCPIPStackAuditReport
    typealias NeighborsReader = () async throws -> NeighborTableAuditReport

    private let readRoutes: RoutesReader
    private let readLedger: LedgerReader
    private let readIPv6: IPv6Reader
    private let runDHCPAudit: DHCPAuditRunner
    private let readProxy: ProxyReader
    private let testMTU: MTURunner
    private let runRouter: RouterRunner
    private let runBonjour: BonjourRunner
    private let sampleStack: StackSampler
    private let readNeighbors: NeighborsReader
    private let now: () -> Date

    private var routeToken = 0
    private var configurationToken = 0
    private var dhcpAuditToken = 0
    private var proxyToken = 0
    private var mtuToken = 0
    private var routerToken = 0
    private var bonjourToken = 0
    private var stackToken = 0
    private var neighborsToken = 0

    static let routesSource = "netstat -rn -f inet"
    static let configurationSource = "SystemConfiguration + netstat -rn -f inet6"
    static let proxySource = "SystemConfiguration"
    static let mtuSource = "/sbin/ping -D"
    static let routerSource = "UPnP M-SEARCH · NAT-PMP · PCP"
    static let bonjourSource = "Bonjour multicast"
    static let stackSource = "netstat -s · netstat -i · netstat -m"
    static let neighborsSource = "arp -an · ndp -an"

    init(
        readRoutes: @escaping RoutesReader = { try await RouteTableReader().read() },
        readLedger: @escaping LedgerReader = {
            await Task.detached(priority: .utility) { DHCPDNSLedgerReader.read() }.value
        },
        readIPv6: @escaping IPv6Reader = { await IPv6RealityReader.read() },
        runDHCPAudit: @escaping DHCPAuditRunner = { await DHCPConfigurationAuditService.run(interface: $0) },
        readProxy: @escaping ProxyReader = { await ProxyAuditService.run() },
        testMTU: @escaping MTURunner = { await PathMTUProbeService.run(host: $0) },
        runRouter: @escaping RouterRunner = { await RouterServicesProbe.run() },
        runBonjour: @escaping BonjourRunner = { await BonjourServiceAuditService.run() },
        sampleStack: @escaping StackSampler = { await TCPIPStackAuditService.run(interval: 5) },
        readNeighbors: @escaping NeighborsReader = { await NeighborTableAuditService.run() },
        now: @escaping () -> Date = Date.init
    ) {
        self.readRoutes = readRoutes
        self.readLedger = readLedger
        self.readIPv6 = readIPv6
        self.runDHCPAudit = runDHCPAudit
        self.readProxy = readProxy
        self.testMTU = testMTU
        self.runRouter = runRouter
        self.runBonjour = runBonjour
        self.sampleStack = sampleStack
        self.readNeighbors = readNeighbors
        self.now = now
    }

    func isBusy(for tab: NetworkMonitorTab) -> Bool {
        switch tab {
        case .overview: return false
        case .routes: return routesState.isBusy
        case .configuration: return configurationState.isBusy || dhcpAuditState.isBusy
        case .path: return proxyState.isBusy || mtuState.isBusy
        case .router: return routerState.isBusy
        case .bonjour: return bonjourState.isBusy
        case .stack: return stackState.isBusy
        case .neighbors: return neighborsState.isBusy
        }
    }

    func loadRoutes() async {
        routeToken += 1
        let token = routeToken
        routesState.begin(source: Self.routesSource)
        do {
            let read = try await readRoutes()
            guard token == routeToken else { return }
            let at = now()
            routes = read
            routesState.succeed(at: at, source: Self.routesSource, isEmpty: read.isEmpty)
            _ = routeChangeLog.observe(read, at: at)
        } catch {
            guard token == routeToken else { return }
            routesState.fail(
                String(
                    format: String(localized: "Could not load routes: %@"),
                    error.localizedDescription))
        }
    }

    func loadConfiguration() async {
        configurationToken += 1
        let token = configurationToken
        configurationState.begin(source: Self.configurationSource)
        do {
            let read = try await readLedger()
            let ipv6 = try await readIPv6()
            guard token == configurationToken else { return }
            guard read.generatedAt != .distantPast else {
                configurationState.fail(
                    String(localized: "SystemConfiguration did not return DHCP lease or DNS state."))
                return
            }
            let at = now()
            ledger = read
            ipv6Report = ipv6
            configurationState.succeed(at: at, source: Self.configurationSource)
        } catch {
            guard token == configurationToken else { return }
            configurationState.fail(
                String(
                    format: String(localized: "Could not read %@: %@"),
                    String(localized: "DHCP lease and DNS"), error.localizedDescription))
        }
    }

    func loadDHCPAudit(interface: String) async {
        dhcpAuditToken += 1
        let token = dhcpAuditToken
        let capturedInterface = interface
        let source = "ipconfig getpacket \(capturedInterface)"
        dhcpAuditState.begin(source: source)
        do {
            let report = try await runDHCPAudit(capturedInterface)
            guard token == dhcpAuditToken else { return }
            dhcpAuditInterface = capturedInterface
            dhcpAuditReport = report
            dhcpAuditState.succeed(at: report.generatedAt, source: source)
        } catch {
            guard token == dhcpAuditToken else { return }
            dhcpAuditState.fail(
                String(
                    format: String(localized: "Could not read %@: %@"),
                    String(localized: "DHCP policy check"), error.localizedDescription))
        }
    }

    func loadProxy() async {
        proxyToken += 1
        let token = proxyToken
        proxyState.begin(source: Self.proxySource)
        do {
            let report = try await readProxy()
            guard token == proxyToken else { return }
            proxyReport = report
            proxyState.succeed(at: report.generatedAt, source: Self.proxySource)
        } catch {
            guard token == proxyToken else { return }
            proxyState.fail(
                String(
                    format: String(localized: "Could not read %@: %@"),
                    String(localized: "System proxy and PAC"), error.localizedDescription))
        }
    }

    func runMTUTest() async {
        let target = mtuTarget.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty else { return }
        mtuToken += 1
        let token = mtuToken
        let source = "\(Self.mtuSource) · \(target)"
        mtuState.begin(source: source)
        do {
            let report = try await testMTU(target)
            guard token == mtuToken else { return }
            mtuTestedTarget = report.environment.targetHost
            mtuReport = report
            mtuState.succeed(at: report.testedAt, source: source)
        } catch {
            guard token == mtuToken else { return }
            mtuState.fail(
                String(
                    format: String(localized: "Could not read %@: %@"),
                    String(localized: "Path MTU (IPv4)"), error.localizedDescription))
        }
    }

    func runRouterCheck() async {
        routerToken += 1
        let token = routerToken
        routerState.begin(source: Self.routerSource)
        do {
            let report = try await runRouter()
            guard token == routerToken else { return }
            routerReport = report
            routerState.succeed(at: report.generatedAt, source: Self.routerSource)
        } catch {
            guard token == routerToken else { return }
            routerState.fail(
                String(
                    format: String(localized: "Could not read %@: %@"),
                    String(localized: "Router services"), error.localizedDescription))
        }
    }

    func runBonjourCheck() async {
        bonjourToken += 1
        let token = bonjourToken
        bonjourState.begin(source: Self.bonjourSource)
        do {
            let report = try await runBonjour()
            guard token == bonjourToken else { return }
            bonjourReport = report
            bonjourState.succeed(
                at: report.generatedAt, source: Self.bonjourSource,
                isEmpty: report.services.isEmpty)
        } catch {
            guard token == bonjourToken else { return }
            bonjourState.fail(
                String(
                    format: String(localized: "Could not read %@: %@"),
                    String(localized: "Bonjour services"), error.localizedDescription))
        }
    }

    func runStackSample() async {
        stackToken += 1
        let token = stackToken
        stackState.begin(source: Self.stackSource)
        do {
            let report = try await sampleStack()
            guard token == stackToken else { return }
            stackReport = report
            stackState.succeed(at: report.currentAt, source: Self.stackSource)
        } catch {
            guard token == stackToken else { return }
            stackState.fail(
                String(
                    format: String(localized: "Could not read %@: %@"),
                    String(localized: "TCP/IP stack"), error.localizedDescription))
        }
    }

    func loadNeighbors() async {
        neighborsToken += 1
        let token = neighborsToken
        neighborsState.begin(source: Self.neighborsSource)
        do {
            let report = try await readNeighbors()
            guard token == neighborsToken else { return }
            neighborReport = report
            neighborsState.succeed(
                at: report.generatedAt, source: Self.neighborsSource,
                isEmpty: report.entries.isEmpty)
        } catch {
            guard token == neighborsToken else { return }
            neighborsState.fail(
                String(
                    format: String(localized: "Could not read %@: %@"),
                    String(localized: "Neighbors"), error.localizedDescription))
        }
    }

    // MARK: - Active tab report

    /// Plain-text report for the current tab only. It reads stored values and
    /// never starts a probe.
    func reportText(
        for tab: NetworkMonitorTab, interfaces: InterfacesReport, traffic: TrafficLedger
    ) -> String? {
        let checkedAt = now().formatted(date: .abbreviated, time: .standard)
        var lines: [String] = ["LanFi \(tab.title)", "Generated: \(checkedAt)"]
        switch tab {
        case .overview:
            lines.append("Source: getifaddrs · SystemConfiguration")
            if interfaces.generatedAt != .distantPast {
                lines.append(
                    "Interfaces checked: \(interfaces.generatedAt.formatted(date: .abbreviated, time: .standard))"
                )
                lines.append("Primary: \(interfaces.primaryInterface ?? "-")")
                lines.append("Router: \(interfaces.router ?? "-")")
                lines.append("DNS: \(interfaces.dnsServers.joined(separator: ", "))")
                for interface in interfaces.interfaces {
                    lines.append(
                        "\(interface.bsdName) [\(interface.kind.title)] \(interface.statusLabel) · "
                            + "IPv4 \(interface.ipv4.map(\.address).joined(separator: ", ")) · "
                            + "IPv6 \(interface.ipv6.map(\.address).joined(separator: ", ")) · "
                            + "RX \(interface.rxLabel) TX \(interface.txLabel)")
                }
            } else {
                lines.append("Interfaces: no successful read yet")
            }
            lines.append("")
            lines.append(String(localized: "Data usage"))
            if let updated = traffic.updatedAt {
                lines.append(
                    "Traffic ledger updated: \(updated.formatted(date: .abbreviated, time: .standard))")
            } else {
                lines.append("Traffic ledger: no recorded interval yet")
            }
            for range in TrafficRange.allCases {
                lines.append(
                    "\(range.title): \(TrafficByteFormat.string(traffic.volume(for: range).total))")
            }
        case .routes:
            lines.append(contentsOf: sourceLines(routesState))
            guard routesState.hasLoaded || !routes.isEmpty else { return lines.joined(separator: "\n") }
            lines.append("\(String(localized: "Routes")): \(routes.count)")
            lines.append(
                "\(String(localized: "Default route")): \(defaultRoute(interfaces: interfaces)?.gateway ?? "—")")
            lines.append(
                "\(String(localized: "Primary interface")): \(interfaces.primaryInterface ?? "—")")
            if !routes.isEmpty {
                lines.append("")
                for route in routes {
                    lines.append(
                        "\(route.destination)\t\(route.gateway)\t\(route.flags)\t\(route.interface)")
                }
            } else if routesState.showsEmptyResult {
                lines.append("No routes returned by the last successful read.")
            }
            if !routeChangeLog.entries.isEmpty {
                lines.append("")
                lines.append(String(localized: "Route changes"))
                for change in routeChangeLog.entries {
                    lines.append(
                        "\(change.at.formatted(date: .omitted, time: .shortened)) \(change.summary)")
                }
            }
        case .configuration:
            lines.append(contentsOf: sourceLines(configurationState))
            if let ledger {
                lines.append(String(localized: "DHCP lease and DNS"))
                lines.append(
                    "Ledger read: \(ledger.generatedAt.formatted(date: .abbreviated, time: .standard))"
                )
                for lease in ledger.leases {
                    let item = DHCPLeasePresentation(lease: lease, at: ledger.generatedAt)
                    lines.append(
                        "\(lease.displayName) [\(lease.interfaceName ?? "—")]: \(item.statusLabel) · \(item.leaseSummary())"
                    )
                }
                lines.append(
                    String(
                        format: String(localized: "Offered DNS: %@"),
                        ledger.leases.isEmpty
                            ? String(localized: "not supplied")
                            : Array(Set(ledger.leases.flatMap(\.offeredDNSServers))).sorted()
                                .joined(separator: ", ")))
                lines.append(contentsOf: DHCPDNSLedgerAnalyzer.findings(for: ledger).map(\.text))
                lines.append("")
            }
            if let ipv6Report {
                lines.append(String(localized: "IPv6 reality check"))
                lines.append(contentsOf: ipv6Report.findings.map(\.text))
                lines.append("")
            }
            lines.append(contentsOf: sourceLines(dhcpAuditState))
            if let report = dhcpAuditReport {
                lines.append(String(localized: "DHCP policy check"))
                lines.append(contentsOf: report.findings.map(\.text))
                lines.append(report.caveat)
            }
        case .path:
            lines.append(contentsOf: sourceLines(proxyState))
            if let report = proxyReport {
                lines.append(String(localized: "System proxy and PAC"))
                lines.append(report.settings.summary)
                lines.append(contentsOf: report.findings.map(\.text))
                lines.append(report.caveat)
                lines.append("")
            }
            lines.append(contentsOf: sourceLines(mtuState))
            if let report = mtuReport {
                lines.append(String(localized: "Path MTU (IPv4)"))
                lines.append(
                    String(
                        format: String(localized: "Tested target: %@"),
                        mtuTestedTarget ?? report.environment.targetHost))
                lines.append(
                    "\(report.environment.targetHost) → \(report.environment.targetIPv4 ?? "—") · \(report.environment.interfaceName ?? "—") · \(report.environment.localMTU.map(String.init) ?? "—")"
                )
                lines.append(contentsOf: report.findings.map(\.text))
                if !report.probes.isEmpty {
                    lines.append(
                        report.probes.map { "\($0.packetSize) → \(Self.mtuProbeLabel($0.kind))" }
                            .joined(separator: " · "))
                }
                lines.append(report.caveat)
            }
        case .router:
            lines.append(contentsOf: sourceLines(routerState))
            if let report = routerReport {
                let outcome = RouterServicesOutcome(report: report)
                lines.append(String(localized: "Router services"))
                lines.append(outcome.label)
                lines.append("\(String(localized: "Gateway")): \(report.gateway ?? "—")")
                lines.append("\(String(localized: "UPnP IGD")): \(report.igd?.displayName ?? "—")")
                lines.append(
                    "\(String(localized: "NAT-PMP external IPv4")): \(report.natPMP.externalIPv4 ?? "—")")
                lines.append(contentsOf: report.findings.map(\.text))
                for mapping in report.igd?.portMappings ?? [] {
                    lines.append(Self.mappingLine(mapping))
                }
                lines.append(report.caveat)
            }
        case .bonjour:
            lines.append(contentsOf: sourceLines(bonjourState))
            if let report = bonjourReport {
                let outcome = BonjourAuditOutcome(report: report)
                lines.append(String(localized: "Bonjour services"))
                lines.append(outcome.label)
                lines.append(
                    "\(String(localized: "Services")): \(report.services.count) · \(String(localized: "Types")): \(report.typesObserved)"
                )
                for service in report.services {
                    lines.append(
                        "\(service.type) \(service.name) [\(service.interfaceLabel)]"
                            + (service.txtPreview.isEmpty ? "" : " TXT: \(service.txtPreview)"))
                }
                lines.append(contentsOf: report.findings.map(\.text))
                lines.append(report.caveat)
            }
        case .stack:
            lines.append(contentsOf: sourceLines(stackState))
            if let report = stackReport {
                let presentation = StackSamplePresentation(report: report)
                lines.append(String(localized: "TCP/IP stack"))
                lines.append(presentation.deltaStateLabel)
                lines.append("\(String(localized: "Interface")): \(report.interfaceName ?? "—")")
                lines.append(report.findings.map(\.text).joined(separator: "\n"))
                lines.append(report.caveat)
            }
        case .neighbors:
            lines.append(contentsOf: sourceLines(neighborsState))
            if let report = neighborReport {
                lines.append(String(localized: "Neighbors"))
                lines.append(contentsOf: report.findings.map(\.text))
                for group in NeighborTablePresentation.groups(for: report) {
                    lines.append("[\(group.interface)]")
                    for entry in group.entries {
                        lines.append(
                            "\(entry.ip)\t\(entry.mac ?? "—")\t\(entry.family.rawValue)\t\(entry.state ?? "—")"
                        )
                    }
                }
                lines.append(report.caveat)
            }
        }
        return lines.joined(separator: "\n")
    }

    func defaultRoute(interfaces: InterfacesReport) -> NetworkRoute? {
        let defaults = routes.filter(\.isDefault)
        if let primary = interfaces.primaryInterface,
            let matching = defaults.first(where: { $0.interface == primary })
        {
            return matching
        }
        return defaults.first
    }

    private func sourceLines(_ state: NetworkMonitorLoadState) -> [String] {
        var lines: [String] = []
        if let source = state.source {
            lines.append("Source: \(source)")
        }
        if let date = state.lastSuccessAt {
            lines.append(
                String(
                    format: String(localized: "Checked %@"),
                    date.formatted(date: .abbreviated, time: .standard)))
        }
        if let error = state.errorMessage {
            lines.append(error)
        }
        return lines
    }

    static func mappingLine(_ mapping: UPnPPortMapping) -> String {
        let proto = mapping.protocolName ?? "?"
        let external = mapping.externalPort.map(String.init) ?? "?"
        let client = mapping.internalClient ?? "?"
        let internalPort = mapping.internalPort.map(String.init) ?? "?"
        let description = mapping.description.flatMap { $0.isEmpty ? nil : $0 }
        return ["\(proto) \(external) → \(client):\(internalPort)", description]
            .compactMap { $0 }.joined(separator: " · ")
    }

    static func mtuProbeLabel(_ kind: PathMTUProbeKind) -> String {
        switch kind {
        case .reply: return String(localized: "reply")
        case .fragmentationNeeded: return String(localized: "fragmentation needed")
        case .messageTooLong: return String(localized: "message too long")
        case .noReply: return String(localized: "no reply")
        case .toolFailure: return String(localized: "tool failure")
        }
    }
}
