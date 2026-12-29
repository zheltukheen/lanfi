import AppKit
import SwiftUI
import UniformTypeIdentifiers
import LanFiCore

struct NetworkMonitorToolView: View {
    @ObservedObject var interfaces: InterfacesViewModel
    @ObservedObject var toolkit: ToolkitViewModel
    @StateObject private var accounting = TrafficAccounting.shared
    @StateObject private var monitor = NetworkMonitorModel()
    private var tab: NetworkMonitorTab {
        if let raw = toolkit.currentSubroute, let tab = NetworkMonitorTab(rawValue: raw) { return tab }
        return ProcessInfo.processInfo.arguments.contains("--routes") ? .routes : .overview
    }
    private var routes: [NetworkRoute] { monitor.routes }
    private var routesLoaded: Bool { monitor.routesState.hasLoaded }
    private var routeChangeLog: RouteTableChangeLog { monitor.routeChangeLog }
    private var isLoadingRoutes: Bool { monitor.routesState.isBusy }
    private var routesError: String? { monitor.routesState.errorMessage }
    private var ledger: DHCPDNSLedger? { monitor.ledger }
    private var ipv6Report: IPv6RealityReport? { monitor.ipv6Report }
    private var isLoadingConfiguration: Bool { monitor.configurationState.isBusy }
    private var dhcpAuditReport: DHCPConfigurationAuditReport? { monitor.dhcpAuditReport }
    private var isCheckingDHCPAudit: Bool { monitor.dhcpAuditState.isBusy }
    private var proxyReport: ProxyAuditReport? { monitor.proxyReport }
    private var isLoadingProxy: Bool { monitor.proxyState.isBusy }
    private var mtuReport: PathMTUReport? { monitor.mtuReport }
    private var isTestingMTU: Bool { monitor.mtuState.isBusy }
    private var routerReport: RouterServicesReport? { monitor.routerReport }
    private var isCheckingRouter: Bool { monitor.routerState.isBusy }
    private var bonjourReport: BonjourServiceAuditReport? { monitor.bonjourReport }
    private var isCheckingBonjour: Bool { monitor.bonjourState.isBusy }
    private var stackReport: TCPIPStackAuditReport? { monitor.stackReport }
    private var isSamplingStack: Bool { monitor.stackState.isBusy }
    private var neighborReport: NeighborTableAuditReport? { monitor.neighborReport }
    private var isLoadingNeighbors: Bool { monitor.neighborsState.isBusy }
    @State private var copiedReport = false
    @State private var exportedReportMessage: String?

    var body: some View {
        VStack(spacing: 0) {
            ToolkitHeaderBar {
                AppTabBar(
                    items: [
                        .init(
                            id: NetworkMonitorTab.overview.rawValue,
                            title: "Overview", icon: "gauge"),
                        .init(
                            id: NetworkMonitorTab.routes.rawValue,
                            title: "Routes", icon: "arrow.triangle.branch"),
                        .init(
                            id: NetworkMonitorTab.configuration.rawValue,
                            title: "DHCP & IPv6", icon: "network"),
                        .init(
                            id: NetworkMonitorTab.path.rawValue,
                            title: "Proxy & MTU", icon: "lock.shield"),
                        .init(
                            id: NetworkMonitorTab.router.rawValue,
                            title: "Router services",
                            icon: "dot.radiowaves.left.and.right"),
                        .init(
                            id: NetworkMonitorTab.bonjour.rawValue,
                            title: "Bonjour services", icon: "bonjour"),
                        .init(
                            id: NetworkMonitorTab.stack.rawValue,
                            title: "TCP/IP stack", icon: "waveform.path.ecg"),
                        .init(
                            id: NetworkMonitorTab.neighbors.rawValue,
                            title: "Neighbors", icon: "point.3.connected.trianglepath.dotted"),
                    ],
                    selection: tabSelection)
            } trailing: {
                HStack(spacing: DesignToken.Spacing.small) {
                    if isTabBusy {
                        ProgressView()
                            .controlSize(.small)
                            .accessibilityLabel(Text("Check in progress"))
                    }
                    // Transient status stays in the header's fixed trailing slot
                    // and truncates instead of squeezing the tab strip.
                    if copiedReport {
                        Text("Copied")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    if let message = exportedReportMessage {
                        Text(verbatim: message)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                            .help(Text(verbatim: message))
                    }
                    if let text = currentTabReportText {
                        Menu {
                            Button("Copy report", systemImage: "doc.on.doc") {
                                copyCurrentReport(text)
                            }
                            .keyboardShortcut("c", modifiers: [.command, .shift])
                            Button("Export report…", systemImage: "square.and.arrow.up") {
                                exportReport(text)
                            }
                            .keyboardShortcut("e", modifiers: [.command, .shift])
                        } label: {
                            Label("Report", systemImage: "doc.text")
                        }
                        .disabled(isTabBusy)
                        .help("Report")
                    }
                    if tab == .routes {
                        AppButton(
                            "Refresh", systemImage: "arrow.clockwise", isBusy: isLoadingRoutes
                        ) {
                            Task { await loadRoutes() }
                        }
                        .keyboardShortcut("r", modifiers: .command)
                    } else if tab == .configuration {
                        AppButton(
                            "Refresh", systemImage: "arrow.clockwise",
                            isBusy: isLoadingConfiguration
                        ) {
                            Task { await loadConfiguration() }
                        }
                        .keyboardShortcut("r", modifiers: .command)
                    } else if tab == .path {
                        AppButton(
                            "Refresh", systemImage: "arrow.clockwise", isBusy: isLoadingProxy
                        ) {
                            Task { await loadProxy() }
                        }
                        .keyboardShortcut("r", modifiers: .command)
                    } else if tab == .neighbors {
                        AppButton(
                            "Refresh", systemImage: "arrow.clockwise", isBusy: isLoadingNeighbors
                        ) {
                            Task { await loadNeighbors() }
                        }
                        .keyboardShortcut("r", modifiers: .command)
                    }
                }
            }

            switch tab {
            case .overview:
                VStack(spacing: 0) {
                    usageCard
                        .padding(.horizontal, DesignToken.Spacing.card)
                        .padding(.top, DesignToken.Spacing.medium)
                    InterfacesView(interfaces: interfaces)
                }
            case .routes:
                routesContent
            case .configuration:
                configurationContent
            case .path:
                pathContent
            case .router:
                routerContent
            case .bonjour:
                bonjourContent
            case .stack:
                stackContent
            case .neighbors:
                neighborsContent
            }
        }
        .task(id: tab) {
            #if DEBUG
                if DemoData.isEnabled { return }
            #endif
            if interfaces.report.interfaces.isEmpty {
                await interfaces.refresh()
            }
            if tab == .routes, !routesLoaded { await loadRoutes() }
            if tab == .configuration, monitor.ledger == nil { await loadConfiguration() }
            if tab == .path, monitor.proxyReport == nil { await loadProxy() }
            if tab == .neighbors, monitor.neighborReport == nil { await loadNeighbors() }
        }
    }

    private var pathContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                proxyCard
                mtuCard
            }
            .padding(DesignToken.Spacing.card)
        }
    }

    private var routerContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                routerCard
            }
            .padding(DesignToken.Spacing.card)
        }
    }

    private var bonjourContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                bonjourCard
            }
            .padding(DesignToken.Spacing.card)
        }
    }

    private var stackContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                stackCard
            }
            .padding(DesignToken.Spacing.card)
        }
    }

    private var neighborsContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                neighborsCard
            }
            .padding(DesignToken.Spacing.card)
        }
    }

    @ViewBuilder
    private func readStateDetails(_ state: NetworkMonitorLoadState) -> some View {
        if let error = state.errorMessage {
            ToolkitErrorBanner(message: error)
        }
        if let source = state.source {
            Text(verbatim: "Source: \(source)")
                .font(.caption2.monospaced())
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        if let date = state.lastSuccessAt {
            Text(verbatim: checkedLine(date))
                .font(.caption2)
                .foregroundColor(.secondary)
        }
    }

    private var neighborsCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("Neighbors")
                    Spacer()
                    AppButton(
                        "Check neighbors", systemImage: "magnifyingglass",
                        isBusy: isLoadingNeighbors
                    ) {
                        Task { await loadNeighbors() }
                    }
                }
                Text(
                    "Reads the kernel ARP and NDP tables without root. No packets are sent."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                readStateDetails(monitor.neighborsState)
                if let report = neighborReport {
                    HStack(spacing: DesignToken.Spacing.section) {
                        ToolkitMetric(title: "IPv4", value: "\(report.ipv4.count)")
                        ToolkitMetric(title: "IPv6", value: "\(report.ipv6.count)")
                        ToolkitMetric(title: "Incomplete", value: "\(report.incompleteCount)")
                        Spacer()
                    }
                    ForEach(report.findings) { finding in
                        auditRow(
                            icon: neighborFindingIcon(finding.kind),
                            color: neighborFindingColor(finding.kind), text: finding.text)
                    }
                    if monitor.neighborsState.showsEmptyResult {
                        Text(
                            "The last successful read returned no ARP or NDP entries. This can be normal on a quiet network."
                        )
                        .font(.caption)
                        .foregroundColor(.secondary)
                    }
                    ForEach(NeighborTablePresentation.groups(for: report)) { group in
                        Text(verbatim: "[\(group.interface)]")
                            .font(.caption2.monospaced())
                            .foregroundColor(.secondary)
                        ForEach(Array(group.entries.enumerated()), id: \.offset) { _, entry in
                            Text(
                                verbatim:
                                    "\(entry.ip)  \(entry.mac ?? "—")  \(entry.state.map { "\($0)  " } ?? "")\(entry.family.rawValue.uppercased())"
                            )
                            .font(.caption2.monospaced())
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Text(verbatim: report.caveat)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if monitor.neighborsState.phase == .idle {
                    Text(
                        "No neighbor check has run yet. It reads the local ARP and NDP tables and sends nothing."
                    )
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
            }
        }
    }

    private func neighborFindingIcon(_ kind: NeighborFinding.Kind) -> String {
        switch kind {
        case .summary: return "chart.bar"
        case .duplicateIP: return "exclamationmark.triangle"
        case .incomplete: return "clock"
        case .locallyAdministered, .malformed: return "info.circle"
        case .empty: return "questionmark.circle"
        }
    }

    private func neighborFindingColor(_ kind: NeighborFinding.Kind) -> Color {
        switch kind {
        case .duplicateIP: return AppPalette.warning
        case .summary: return .accentColor
        case .incomplete, .locallyAdministered, .malformed, .empty: return .secondary
        }
    }

    private func loadNeighbors() async {
        await monitor.loadNeighbors()
    }

    private var stackCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("TCP/IP stack")
                    Spacer()
                    AppButton(
                        "Sample 5 s", systemImage: "play.fill", isBusy: isSamplingStack
                    ) {
                        Task { await runStackSample() }
                    }
                }
                Text(
                    "Reads unprivileged netstat counters twice, 5 seconds apart. TCP counters are not measured: macOS zeroes them without root."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                readStateDetails(monitor.stackState)
                if let report = stackReport {
                    Text(verbatim: StackSamplePresentation(report: report).deltaStateLabel)
                        .font(.caption2.weight(.medium))
                        .foregroundColor(
                            StackSamplePresentation(report: report).hadCounterReset
                                ? AppPalette.warning : .secondary)
                    HStack(spacing: DesignToken.Spacing.section) {
                        ToolkitMetric(
                            title: "Interface", value: report.interfaceName ?? "—")
                        ToolkitMetric(
                            title: "IPv4 in / out",
                            value: report.ipMeasured
                                ? "\(report.delta.ipReceived) / \(report.delta.ipSent)" : "—")
                        ToolkitMetric(
                            title: "IPv6 in",
                            value: report.ip6Measured ? "\(report.delta.ip6Received)" : "—")
                        ToolkitMetric(
                            title: "UDP in / out",
                            value: report.udpMeasured
                                ? "\(report.delta.udpReceived) / \(report.delta.udpSent)" : "—")
                        Spacer()
                    }
                    ForEach(report.findings) { finding in
                        auditRow(
                            icon: stackFindingIcon(finding.kind),
                            color: stackFindingColor(finding.kind), text: finding.text)
                    }
                    Text(verbatim: report.caveat)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if monitor.stackState.phase == .idle {
                    Text(
                        "No stack sample has run yet. The sample takes 5 seconds and changes nothing on this Mac."
                    )
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
            }
        }
    }

    private func stackFindingIcon(_ kind: TCPIPStackFinding.Kind) -> String {
        switch kind {
        case .summary: return "chart.bar"
        case .checksum, .outputDrop, .udpIssue, .icmp6Error, .interfaceIssue, .mbufDenied:
            return "exclamationmark.triangle"
        case .icmp6RateLimit: return "info.circle"
        case .counterReset: return "arrow.counterclockwise"
        case .tcpUnavailable: return "lock"
        case .quiet: return "checkmark.circle"
        case .unavailable: return "questionmark.circle"
        }
    }

    private func stackFindingColor(_ kind: TCPIPStackFinding.Kind) -> Color {
        switch kind {
        case .checksum, .outputDrop, .udpIssue, .icmp6Error, .interfaceIssue, .mbufDenied:
            return AppPalette.warning
        case .quiet: return AppPalette.ok
        case .summary: return .accentColor
        case .icmp6RateLimit, .counterReset, .tcpUnavailable, .unavailable: return .secondary
        }
    }

    private func runStackSample() async {
        await monitor.runStackSample()
    }

    private var bonjourCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("Bonjour services")
                    Spacer()
                    AppButton(
                        "Check Bonjour services", systemImage: "magnifyingglass",
                        isBusy: isCheckingBonjour
                    ) {
                        Task { await runBonjourCheck() }
                    }
                }
                Text(
                    "Sends active multicast queries for a short list of service types declared in Info.plist. No connections are made."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                readStateDetails(monitor.bonjourState)
                if let report = bonjourReport {
                    Text(verbatim: BonjourAuditOutcome(report: report).label)
                        .font(.caption2.weight(.medium))
                        .foregroundColor(
                            BonjourAuditOutcome(report: report) == .observed
                                ? AppPalette.ok
                                : BonjourAuditOutcome(report: report) == .empty
                                    ? .secondary : AppPalette.warning)
                    HStack(spacing: DesignToken.Spacing.section) {
                        ToolkitMetric(
                            title: "Services", value: "\(report.services.count)")
                        ToolkitMetric(
                            title: "Types", value: "\(report.typesObserved)")
                        Spacer()
                    }
                    ForEach(Array(report.services.enumerated()), id: \.offset) { _, service in
                        VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                            HStack(spacing: DesignToken.Spacing.small) {
                                Text(verbatim: service.name)
                                    .font(Theme.Typography.captionEmphasis)
                                Text(verbatim: service.type)
                                    .font(.caption2.monospaced())
                                    .foregroundColor(.secondary)
                                Spacer()
                            }
                            Text(
                                String(
                                    format: String(localized: "Interfaces: %@"),
                                    service.interfaceLabel)
                            )
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            if !service.txtPreview.isEmpty {
                                Text(
                                    String(
                                        format: String(localized: "TXT: %@"),
                                        service.txtPreview)
                                )
                                .font(.caption2.monospaced())
                                .foregroundColor(.secondary)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        Divider()
                    }
                    ForEach(report.findings) { finding in
                        auditRow(
                            icon: bonjourFindingIcon(finding.kind),
                            color: bonjourFindingColor(finding.kind), text: finding.text)
                    }
                    Text(verbatim: report.caveat)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if monitor.bonjourState.phase == .idle {
                    Text(
                        "No Bonjour check has run yet. macOS can ask for Local Network access on the first check."
                    )
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
            }
        }
    }

    private func bonjourFindingIcon(_ kind: BonjourServiceFinding.Kind) -> String {
        switch kind {
        case .observed: return "checkmark.circle"
        case .empty: return "questionmark.circle"
        case .remoteAccess: return "terminal"
        case .fileSharing: return "folder"
        case .printing: return "printer"
        case .media: return "play.rectangle"
        case .webInterface: return "globe"
        case .permissionDenied: return "hand.raised"
        case .unavailable: return "exclamationmark.triangle"
        }
    }

    private func bonjourFindingColor(_ kind: BonjourServiceFinding.Kind) -> Color {
        switch kind {
        case .observed: return AppPalette.ok
        case .empty: return .secondary
        case .remoteAccess: return .accentColor
        case .fileSharing, .printing, .media, .webInterface: return .accentColor
        case .permissionDenied, .unavailable: return AppPalette.warning
        }
    }

    private func runBonjourCheck() async {
        await monitor.runBonjourCheck()
    }

    private var routerCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("Router services")
                    Spacer()
                    AppButton(
                        "Check router services", systemImage: "magnifyingglass",
                        isBusy: isCheckingRouter
                    ) {
                        Task { await runRouterCheck() }
                    }
                }
                Text(
                    "Sends a UPnP M-SEARCH, a NAT-PMP request and a PCP ANNOUNCE on the LAN. Read-only: no port mapping is created or removed."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                readStateDetails(monitor.routerState)
                if let report = routerReport {
                    let outcome = RouterServicesOutcome(report: report)
                    Text(verbatim: outcome.label)
                        .font(.caption2.weight(.medium))
                        .foregroundColor(
                            outcome == .responded
                                ? AppPalette.ok
                                : outcome == .partial ? AppPalette.warning : .secondary)
                    HStack(spacing: DesignToken.Spacing.section) {
                        ToolkitMetric(
                            title: "Gateway", value: report.gateway ?? "—")
                        ToolkitMetric(
                            title: "UPnP IGD", value: report.igd?.displayName ?? "—")
                        ToolkitMetric(
                            title: "NAT-PMP external IPv4",
                            value: report.natPMP.externalIPv4 ?? "—")
                        Spacer()
                    }
                    ForEach(report.findings) { finding in
                        auditRow(
                            icon: routerFindingIcon(finding.kind),
                            color: routerFindingColor(finding.kind), text: finding.text)
                    }
                    if let igd = report.igd, !igd.portMappings.isEmpty {
                        VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                            ForEach(Array(igd.portMappings.enumerated()), id: \.offset) { _, mapping in
                                Text(verbatim: mappingLine(mapping))
                                    .font(.caption2.monospaced())
                                    .foregroundColor(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    Text(verbatim: report.caveat)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if monitor.routerState.phase == .idle {
                    Text(
                        "No router probe has run yet. The check is read-only and uses the LAN interfaces of this Mac."
                    )
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
            }
        }
    }

    private func mappingLine(_ mapping: UPnPPortMapping) -> String {
        let proto = mapping.protocolName ?? "?"
        let external = mapping.externalPort.map(String.init) ?? "?"
        let client = mapping.internalClient ?? "?"
        let internalPort = mapping.internalPort.map(String.init) ?? "?"
        let description = mapping.description.flatMap { $0.isEmpty ? nil : $0 }
        return ["\(proto) \(external) → \(client):\(internalPort)", description]
            .compactMap { $0 }.joined(separator: " · ")
    }

    private func routerFindingIcon(_ kind: RouterServicesFinding.Kind) -> String {
        switch kind {
        case .upnpFound, .natPMPFound, .pcpFound: return "checkmark.circle"
        case .upnpNotFound, .natPMPNotFound, .pcpNotFound: return "questionmark.circle"
        case .externalIP: return "globe"
        case .mappings: return "arrow.triangle.swap"
        case .mappingAuth: return "lock"
        case .mappingUnavailable: return "info.circle"
        }
    }

    private func routerFindingColor(_ kind: RouterServicesFinding.Kind) -> Color {
        switch kind {
        case .upnpFound, .natPMPFound, .pcpFound: return AppPalette.ok
        case .mappingAuth: return AppPalette.warning
        case .upnpNotFound, .natPMPNotFound, .pcpNotFound, .mappingUnavailable: return .secondary
        case .externalIP, .mappings: return .accentColor
        }
    }

    private func runRouterCheck() async {
        await monitor.runRouterCheck()
    }

    private var proxyCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("System proxy and PAC")
                    Spacer()
                    Text("Read-only · SystemConfiguration")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                readStateDetails(monitor.proxyState)
                if let report = proxyReport {
                    HStack(spacing: DesignToken.Spacing.section) {
                        ToolkitMetric(
                            title: "Enabled proxy entries",
                            value: "\(report.settings.enabledCount)")
                        ToolkitMetric(
                            title: "Exceptions", value: "\(report.settings.exceptions.count)")
                        ToolkitMetric(
                            title: "PAC",
                            value: report.settings.pacEnabled
                                ? String(localized: "Enabled") : String(localized: "Off"))
                        Spacer()
                    }
                    Text(
                        String(
                            format: String(localized: "Global proxy summary: %@"),
                            report.settings.summary)
                    )
                    .font(.caption.monospaced())
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    ForEach(report.findings) { finding in
                        auditRow(
                            icon: proxyFindingIcon(finding.kind),
                            color: proxyFindingColor(finding.kind), text: finding.text)
                    }
                    Text(verbatim: report.caveat)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if monitor.proxyState.showsInitialProgress {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Text("No proxy read is available for this tab.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private var mtuCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("Path MTU (IPv4)")
                    Spacer()
                    Text("/sbin/ping -D")
                        .font(.caption2.monospaced())
                        .foregroundColor(.secondary)
                }
                HStack(spacing: DesignToken.Spacing.small) {
                    TextField("Target host", text: $monitor.mtuTarget)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 220)
                    AppButton("Test path MTU", systemImage: "play.fill", isBusy: isTestingMTU) {
                        Task { await runMTUTest() }
                    }
                    .disabled(monitor.mtuTarget.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    Spacer()
                }
                Text(
                    "Sends a few DF pings to one host to find the largest packet size that completes. No administrator rights and no settings changes."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                readStateDetails(monitor.mtuState)
                if let report = mtuReport {
                    Text(
                        String(
                            format: String(localized: "Tested target: %@"),
                            monitor.mtuTestedTarget ?? report.environment.targetHost)
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    HStack(spacing: DesignToken.Spacing.section) {
                        ToolkitMetric(
                            title: "Resolved IPv4",
                            value: report.environment.targetIPv4 ?? "—")
                        ToolkitMetric(
                            title: "Interface",
                            value: report.environment.interfaceName ?? "—")
                        ToolkitMetric(
                            title: "Local MTU",
                            value: report.environment.localMTU.map(String.init) ?? "—")
                        Spacer()
                    }
                    ForEach(report.findings) { finding in
                        auditRow(
                            icon: mtuFindingIcon(finding.kind),
                            color: mtuFindingColor(finding.kind), text: finding.text)
                    }
                    if !report.probes.isEmpty {
                        Text(
                            String(
                                format: String(localized: "Probes: %@"),
                                report.probes.map {
                                    "\($0.packetSize) → \(mtuProbeLabel($0.kind))"
                                }.joined(separator: " · "))
                        )
                        .font(.caption2.monospaced())
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(verbatim: report.caveat)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func auditRow(icon: String, color: Color, text: String) -> some View {
        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
            Image(systemName: icon)
                .font(.caption2)
                .foregroundColor(color)
                .frame(width: DesignToken.Layout.rowIconSlot)
                .accessibilityHidden(true)
            Text(verbatim: text)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: text))
    }

    private func proxyFindingIcon(_ kind: ProxyAuditFinding.Kind) -> String {
        switch kind {
        case .noProxy: return "checkmark.circle"
        case .proxy: return "arrow.triangle.swap"
        case .pac: return "doc.text"
        case .pacProbe: return "questionmark.circle"
        case .wpad: return "info.circle"
        case .noFallback: return "exclamationmark.triangle"
        case .scoped, .supplemental, .perApp: return "info.circle"
        }
    }

    private func proxyFindingColor(_ kind: ProxyAuditFinding.Kind) -> Color {
        switch kind {
        case .noProxy: return AppPalette.ok
        case .noFallback: return AppPalette.warning
        case .proxy, .pac, .wpad, .scoped, .supplemental, .perApp: return .accentColor
        case .pacProbe: return .secondary
        }
    }

    private func mtuFindingIcon(_ kind: PathMTUFinding.Kind) -> String {
        switch kind {
        case .unreachable: return "exclamationmark.triangle"
        case .lowerBound: return "checkmark.circle"
        case .bracketed: return "arrow.left.and.right"
        case .routerCeiling: return "arrow.down.to.line"
        case .silentDrop: return "questionmark.circle"
        case .localLimit: return "info.circle"
        case .tunnelCaveat: return "lock.shield"
        case .unknown: return "questionmark.circle"
        }
    }

    private func mtuFindingColor(_ kind: PathMTUFinding.Kind) -> Color {
        switch kind {
        case .lowerBound: return AppPalette.ok
        case .unreachable, .silentDrop: return AppPalette.warning
        case .bracketed, .routerCeiling: return AppPalette.warning
        case .tunnelCaveat: return .accentColor
        case .localLimit, .unknown: return .secondary
        }
    }

    private func mtuProbeLabel(_ kind: PathMTUProbeKind) -> String {
        switch kind {
        case .reply: return String(localized: "reply")
        case .fragmentationNeeded: return String(localized: "fragmentation needed")
        case .messageTooLong: return String(localized: "message too long")
        case .noReply: return String(localized: "no reply")
        case .toolFailure: return String(localized: "tool failure")
        }
    }

    private func loadProxy() async {
        await monitor.loadProxy()
    }

    private func runMTUTest() async {
        await monitor.runMTUTest()
    }

    private var dhcpAuditCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("DHCP policy check")
                    Spacer()
                    AppButton(
                        "Check DHCP policy", systemImage: "magnifyingglass",
                        isBusy: isCheckingDHCPAudit
                    ) {
                        Task { await runDHCPAudit() }
                    }
                }
                Text(
                    "Reads the DHCP reply this Mac accepted with ipconfig getpacket. No packets are sent."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                readStateDetails(monitor.dhcpAuditState)
                if let report = dhcpAuditReport {
                    ForEach(report.findings) { finding in
                        auditRow(
                            icon: dhcpAuditFindingIcon(finding.kind),
                            color: dhcpAuditFindingColor(finding.kind), text: finding.text)
                    }
                    Text(verbatim: report.caveat)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if monitor.dhcpAuditState.phase == .idle {
                    Text(
                        "No DHCP policy check has run yet. It reads the accepted DHCP reply and sends nothing."
                    )
                    .font(.caption)
                    .foregroundColor(.secondary)
                }
            }
        }
    }

    private func dhcpAuditFindingIcon(_ kind: DHCPConfigurationFinding.Kind) -> String {
        switch kind {
        case .summary: return "chart.bar"
        case .gatewayOutsideSubnet, .serverIdentifierOutsideSubnet, .shortLease, .missingLeaseTime,
            .linkLocalDNS:
            return "exclamationmark.triangle"
        case .duplicateRouter, .duplicateDNS, .infiniteLease, .routerShadowed,
            .searchDomainMismatch, .manualDNSOverride, .duplicateNameserver:
            return "info.circle"
        case .dnsOutsideSubnet: return "network"
        case .noLease: return "questionmark.circle"
        }
    }

    private func dhcpAuditFindingColor(_ kind: DHCPConfigurationFinding.Kind) -> Color {
        switch kind {
        case .gatewayOutsideSubnet, .serverIdentifierOutsideSubnet, .shortLease, .missingLeaseTime,
            .linkLocalDNS:
            return AppPalette.warning
        case .summary: return .accentColor
        default: return .secondary
        }
    }

    private func runDHCPAudit() async {
        let interface = interfaces.report.primaryInterface ?? "en0"
        await monitor.loadDHCPAudit(interface: interface)
    }

    private var configurationContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                readStateDetails(monitor.configurationState)
                dhcpLeaseCard
                dhcpAuditCard
                ipv6Card
            }
            .padding(DesignToken.Spacing.card)
        }
    }

    private var dhcpLeaseCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("DHCP lease and DNS")
                    Spacer()
                    Text("Read-only · SystemConfiguration")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                if let ledger {
                    HStack(spacing: DesignToken.Spacing.section) {
                        ToolkitMetric(
                            title: "DHCPv4 leases", value: "\(ledger.leases.count)")
                        ToolkitMetric(
                            title: "Default resolver",
                            value: ledger.defaultDNSServers.isEmpty
                                ? "—" : ledger.defaultDNSServers.joined(separator: ", "))
                        Spacer()
                    }
                    if ledger.leases.isEmpty {
                        Text(
                            "No active DHCPv4 lease was found. A service may use a static address or only IPv6; static DNS is not a DHCP failure."
                        )
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    } else {
                        ForEach(ledger.leases) { lease in
                            leaseRow(lease)
                            Divider()
                        }
                    }
                    ForEach(DHCPDNSLedgerAnalyzer.findings(for: ledger)) { finding in
                        dhcpFindingRow(finding)
                    }
                    Text(
                        "The default resolver is the global DNS list, not the answer for every query. VPN, IPv6 DNS and per-service settings can change it."
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                } else if monitor.configurationState.showsInitialProgress {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Text("No DHCP lease read is available for this tab.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private func leaseRow(_ lease: DHCPLeaseSnapshot) -> some View {
        let presentation = DHCPLeasePresentation(
            lease: lease, at: ledger?.generatedAt ?? Date())
        return VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
            HStack(spacing: DesignToken.Spacing.small) {
                Text(verbatim: lease.displayName)
                    .font(Theme.Typography.captionEmphasis)
                Text(verbatim: lease.interfaceName ?? "—")
                    .font(.caption2.monospaced())
                    .foregroundColor(.secondary)
                if lease.hasManualOverride {
                    Text("Manual DNS")
                        .font(.caption2)
                        .foregroundColor(AppPalette.warning)
                }
                Spacer()
                Text(lease.isPrimaryIPv4 ? "Primary IPv4" : "Service")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            Text(verbatim: presentation.statusLabel)
                .font(.caption2.weight(.medium))
                .foregroundColor(
                    presentation.health == .expired || presentation.health == .expiring
                        ? AppPalette.warning : .secondary)
            Text(
                String(
                    format: String(localized: "Lease: %@"), presentation.leaseSummary())
            )
            .font(.caption2)
            .foregroundColor(.secondary)
            Text(
                String(
                    format: String(localized: "Offered DNS: %@"),
                    presentation.offeredDNSText)
            )
            .font(.caption2)
            .foregroundColor(.secondary)
            Text(
                String(
                    format: String(localized: "Service resolver: %@"),
                    presentation.serviceDNSText)
            )
            .font(.caption2)
            .foregroundColor(.secondary)
        }
    }

    private func leaseSummary(_ lease: DHCPLeaseSnapshot) -> String {
        if lease.isInfiniteLease { return String(localized: "infinite") }
        if let expiry = lease.leaseExpiry {
            return String(
                format: String(localized: "expires %@"),
                expiry.formatted(date: .abbreviated, time: .shortened))
        }
        if let seconds = lease.leaseSeconds {
            return String(format: String(localized: "%lld seconds supplied"), Int(seconds))
        }
        return String(localized: "not reported")
    }

    private func dhcpFindingRow(_ finding: DHCPDNSLedgerFinding) -> some View {
        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
            Image(systemName: dhcpFindingIcon(finding.kind))
                .font(.caption2)
                .foregroundColor(dhcpFindingColor(finding.kind))
                .frame(width: DesignToken.Layout.rowIconSlot)
            Text(verbatim: finding.text)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private func dhcpFindingIcon(_ kind: DHCPDNSLedgerFinding.Kind) -> String {
        switch kind {
        case .noLease: return "info.circle"
        case .expiringLease: return "clock.badge.exclamationmark"
        case .manualOverride: return "hand.raised"
        case .offeredNotUsed: return "arrow.triangle.swap"
        case .dnsMatches: return "checkmark.circle"
        case .splitDNS: return "arrow.triangle.branch"
        case .ipv6DNS: return "info.circle"
        }
    }

    private func dhcpFindingColor(_ kind: DHCPDNSLedgerFinding.Kind) -> Color {
        switch kind {
        case .noLease, .ipv6DNS: return .secondary
        case .expiringLease: return AppPalette.warning
        case .manualOverride: return .accentColor
        case .offeredNotUsed: return AppPalette.warning
        case .dnsMatches: return AppPalette.ok
        case .splitDNS: return .accentColor
        }
    }

    private var ipv6Card: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("IPv6 reality check")
                    Spacer()
                    Text("netstat -rn -f inet6 + SystemConfiguration")
                        .font(.caption2.monospaced())
                        .foregroundColor(.secondary)
                }
                if let report = ipv6Report {
                    HStack(spacing: DesignToken.Spacing.section) {
                        ToolkitMetric(
                            title: "Global addresses", value: "\(report.globalAddressCount)")
                        ToolkitMetric(
                            title: "IPv6 default routes",
                            value: "\(report.defaultRoutes.count)")
                        ToolkitMetric(
                            title: "IPv6 DNS servers",
                            value:
                                "\(report.dnsServers.filter { $0.contains(":") }.count)")
                        Spacer()
                    }
                    ForEach(report.findings) { finding in
                        ipv6FindingRow(finding)
                    }
                    if !report.defaultRoutes.isEmpty {
                        Text(
                            String(
                                format: String(localized: "Default routes: %@"),
                                report.defaultRoutes.map { "\($0.gateway) · \($0.interface)" }
                                    .joined(separator: "; "))
                        )
                        .font(.caption2.monospaced())
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(
                        "Checks stored addresses, flags and routes. It does not measure reachability or prove which address a connection uses."
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                } else if monitor.configurationState.showsInitialProgress {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Text("No IPv6 check is available for this tab.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private func ipv6FindingRow(_ finding: IPv6RealityFinding) -> some View {
        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
            Image(systemName: ipv6FindingIcon(finding.kind))
                .font(.caption2)
                .foregroundColor(ipv6FindingColor(finding.kind))
                .frame(width: DesignToken.Layout.rowIconSlot)
            Text(verbatim: finding.text)
                .font(.caption)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private func ipv6FindingIcon(_ kind: IPv6RealityFinding.Kind) -> String {
        switch kind {
        case .unavailable: return "questionmark.circle"
        case .missingDefaultRoute: return "exclamationmark.triangle"
        case .routerNotInRoutes: return "arrow.triangle.swap"
        case .defaultOnOtherInterface: return "info.circle"
        case .multiplePrefixes: return "info.circle"
        case .deprecatedOnly: return "clock"
        case .addressModes: return "info.circle"
        case .linkLocalDNS: return "info.circle"
        case .noGlobalIPv6: return "checkmark.circle"
        case .clean: return "checkmark.circle"
        }
    }

    private func ipv6FindingColor(_ kind: IPv6RealityFinding.Kind) -> Color {
        switch kind {
        case .unavailable: return .secondary
        case .missingDefaultRoute: return AppPalette.warning
        case .routerNotInRoutes: return AppPalette.warning
        case .defaultOnOtherInterface, .multiplePrefixes, .addressModes, .linkLocalDNS:
            return .accentColor
        case .deprecatedOnly: return AppPalette.warning
        case .noGlobalIPv6, .clean: return AppPalette.ok
        }
    }

    private func loadConfiguration() async {
        await monitor.loadConfiguration()
    }

    private var isTabBusy: Bool {
        monitor.isBusy(for: tab)
    }

    private func copyCurrentReport(_ text: String) {
        Clipboard.copy(text)
        copiedReport = true
        NSAccessibility.post(
            element: NSApp.mainWindow as Any,
            notification: .announcementRequested,
            userInfo: [
                .announcement: String(localized: "Report copied to clipboard"),
                .priority: NSAccessibilityPriorityLevel.high.rawValue,
            ])
        Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            copiedReport = false
        }
    }

    private func exportReport(_ text: String) {
        let markdown = ReportRedactor.markdown(
            from: text, title: String(localized: "Network Monitor report"))
        let panel = NSSavePanel()
        panel.allowedContentTypes = [
            UTType(filenameExtension: "md", conformingTo: .plainText) ?? .plainText
        ]
        panel.allowsOtherFileTypes = false
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        panel.title = String(localized: "Export report")
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        panel.nameFieldStringValue = "LanFi-Report-\(formatter.string(from: Date())).md"

        let finish: (NSApplication.ModalResponse) -> Void = { response in
            guard response == .OK, let url = panel.url else { return }
            panel.orderOut(nil)
            do {
                try ReportFileWriter.write(markdown, to: url)
                let message = String(
                    format: String(localized: "Exported %@"), url.lastPathComponent)
                exportedReportMessage = message
                NSAccessibility.post(
                    element: NSApp.mainWindow as Any,
                    notification: .announcementRequested,
                    userInfo: [
                        .announcement: message,
                        .priority: NSAccessibilityPriorityLevel.medium.rawValue,
                    ])
            } catch {
                presentExportError(error, url: url)
            }
        }

        if let window = NSApp.keyWindow ?? NSApp.mainWindow,
            window.isVisible, !window.isMiniaturized
        {
            panel.beginSheetModal(for: window, completionHandler: finish)
        } else {
            finish(panel.runModal())
        }
    }

    private func presentExportError(_ error: Error, url: URL) {
        let message = String(format: String(localized: "Export failed: %@"), error.localizedDescription)
        NSAccessibility.post(
            element: NSApp.mainWindow as Any,
            notification: .announcementRequested,
            userInfo: [
                .announcement: String(format: String(localized: "Export failed. %@"), message),
                .priority: NSAccessibilityPriorityLevel.high.rawValue,
            ])
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = String(localized: "Couldn't export the report")
        alert.informativeText = "\(message)\n\n\(url.path)"
        alert.addButton(withTitle: String(localized: "OK"))
        if let window = NSApp.keyWindow ?? NSApp.mainWindow, window.isVisible {
            alert.beginSheetModal(for: window)
        } else {
            alert.runModal()
        }
    }

    private func checkedLine(_ date: Date) -> String {
        String(
            format: String(localized: "Checked %@"),
            date.formatted(date: .omitted, time: .standard))
    }

    /// Plain-text report for the current tab, built only from data already on
    /// screen. Nothing here triggers a new probe.
    private var currentTabReportText: String? {
        monitor.reportText(for: tab, interfaces: interfaces.report, traffic: accounting.ledger)
    }

    private var legacyTabReportText: String? {
        switch tab {
        case .overview:
            return nil
        default:
            break
        }
        return legacyTabReportTextBody
    }

    private var legacyTabReportTextBody: String? {
        switch tab {
        case .overview:
            return nil
        case .routes:
            guard !routes.isEmpty else { return nil }
            var lines = [
                String(localized: "Routes") + ": \(routes.count)",
                String(localized: "Default route") + ": \(defaultRoute?.gateway ?? "—")",
                String(localized: "Primary interface") + ": \(interfaces.report.primaryInterface ?? "—")",
                "",
            ]
            for route in routes {
                lines.append(
                    "\(route.destination)\t\(route.gateway)\t\(route.flags)\t\(route.interface)")
            }
            return lines.joined(separator: "\n")
        case .configuration:
            var lines: [String] = []
            if let ledger {
                lines.append(String(localized: "DHCP lease and DNS"))
                lines.append(checkedLine(ledger.generatedAt))
                for lease in ledger.leases {
                    lines.append(
                        "\(lease.displayName) [\(lease.interfaceName ?? "—")]: \(leaseSummary(lease))")
                }
                lines.append(
                    String(
                        format: String(localized: "Offered DNS: %@"),
                        leaseDNSText(ledger.leases)))
                lines.append(contentsOf: DHCPDNSLedgerAnalyzer.findings(for: ledger).map(\.text))
                lines.append("")
            }
            if let ipv6Report {
                lines.append(String(localized: "IPv6 reality check"))
                lines.append(contentsOf: ipv6Report.findings.map(\.text))
            }
            if let report = dhcpAuditReport {
                lines.append(String(localized: "DHCP policy check"))
                lines.append(contentsOf: report.findings.map(\.text))
                lines.append(report.caveat)
            }
            return lines.isEmpty ? nil : lines.joined(separator: "\n")
        case .path:
            var lines: [String] = []
            if let report = proxyReport {
                lines.append(String(localized: "System proxy and PAC"))
                lines.append(checkedLine(report.generatedAt))
                lines.append(report.settings.summary)
                lines.append(contentsOf: report.findings.map(\.text))
                lines.append(report.caveat)
                lines.append("")
            }
            if let report = mtuReport {
                lines.append(String(localized: "Path MTU (IPv4)"))
                lines.append(checkedLine(report.testedAt))
                lines.append(
                    "\(report.environment.targetHost) → \(report.environment.targetIPv4 ?? "—") · \(report.environment.interfaceName ?? "—") · \(report.environment.localMTU.map(String.init) ?? "—")"
                )
                lines.append(contentsOf: report.findings.map(\.text))
                if !report.probes.isEmpty {
                    lines.append(
                        report.probes.map { "\($0.packetSize) → \(mtuProbeLabel($0.kind))" }
                            .joined(separator: " · "))
                }
                lines.append(report.caveat)
            }
            return lines.isEmpty ? nil : lines.joined(separator: "\n")
        case .router:
            guard let report = routerReport else { return nil }
            var lines = [String(localized: "Router services"), checkedLine(report.generatedAt)]
            lines.append(
                "\(String(localized: "Gateway")): \(report.gateway ?? "—")")
            lines.append(
                "\(String(localized: "UPnP IGD")): \(report.igd?.displayName ?? "—")")
            lines.append(
                "\(String(localized: "NAT-PMP external IPv4")): \(report.natPMP.externalIPv4 ?? "—")")
            lines.append(contentsOf: report.findings.map(\.text))
            for mapping in report.igd?.portMappings ?? [] {
                lines.append(mappingLine(mapping))
            }
            lines.append(report.caveat)
            return lines.joined(separator: "\n")
        case .bonjour:
            guard let report = bonjourReport else { return nil }
            var lines = [
                String(localized: "Bonjour services"), checkedLine(report.generatedAt),
                "\(String(localized: "Services")): \(report.services.count) · \(String(localized: "Types")): \(report.typesObserved)",
            ]
            for service in report.services {
                lines.append(
                    "\(service.type) \(service.name) [\(service.interfaceLabel)]"
                        + (service.txtPreview.isEmpty ? "" : " TXT: \(service.txtPreview)"))
            }
            lines.append(contentsOf: report.findings.map(\.text))
            lines.append(report.caveat)
            return lines.joined(separator: "\n")
        case .stack:
            guard let report = stackReport else { return nil }
            var lines = [String(localized: "TCP/IP stack"), checkedLine(report.currentAt)]
            lines.append(
                "\(String(localized: "Interface")): \(report.interfaceName ?? "—")")
            lines.append(
                report.findings.map(\.text).joined(separator: "\n"))
            lines.append(report.caveat)
            return lines.joined(separator: "\n")
        case .neighbors:
            guard let report = neighborReport else { return nil }
            var lines = [String(localized: "Neighbors"), checkedLine(report.generatedAt)]
            lines.append(contentsOf: report.findings.map(\.text))
            for entry in report.entries {
                lines.append(
                    "\(entry.ip)\t\(entry.mac ?? "—")\t\(entry.interface ?? "—")\t\(entry.state ?? "—")")
            }
            lines.append(report.caveat)
            return lines.joined(separator: "\n")
        }
    }

    private func leaseDNSText(_ leases: [DHCPLeaseSnapshot]) -> String {
        let servers = Array(Set(leases.flatMap(\.offeredDNSServers))).sorted()
        return servers.isEmpty ? String(localized: "not supplied") : servers.joined(separator: ", ")
    }

    private var routesContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                readStateDetails(monitor.routesState)
                if !routes.isEmpty {
                    summary
                    routesTable
                    if !routeChangeLog.entries.isEmpty {
                        routeChangesCard
                    }
                } else if monitor.routesState.showsEmptyResult {
                    ToolkitEmptyState(
                        icon: "arrow.triangle.branch",
                        title: "No routes found",
                        message: "The last successful read returned an empty IPv4 route table."
                    )
                }
            }
            .padding(DesignToken.Spacing.card)
        }
    }

    private var tabSelection: Binding<String> {
        Binding(
            get: { tab.rawValue },
            set: { raw in toolkit.select(.networkMonitor, subroute: raw) })
    }

    @State private var showingResetUsage = false

    /// P2: day/week/month/total volumes from the interface counters, stored
    /// locally next to the other LanFi stores.
    private var usageCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("Data usage")
                    Spacer()
                    AppButton("Export CSV…") { accounting.exportCSV() }
                    AppButton("Reset", tone: .quiet) { showingResetUsage = true }
                }
                HStack(spacing: DesignToken.Spacing.section) {
                    ForEach(TrafficRange.allCases) { range in
                        ToolkitMetric(
                            title: LocalizedStringKey(range.title),
                            value: TrafficByteFormat.string(accounting.volume(range).total))
                    }
                    Spacer()
                }
                Text(
                    "Counted from the interface byte counters once a minute; the ledger stays on this Mac."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                if let updated = accounting.ledger.updatedAt {
                    Text(verbatim: checkedLine(updated))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                } else {
                    Text("No traffic interval has been recorded yet.")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
        .confirmationDialog(
            "Reset the traffic ledger?",
            isPresented: $showingResetUsage,
            titleVisibility: .visible
        ) {
            Button("Reset", role: .destructive) { accounting.reset() }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(
                "All traffic totals recorded on this Mac are cleared, including every day and interface. This cannot be undone."
            )
        }
    }

    private var summary: some View {
        ToolkitCard {
            HStack(spacing: DesignToken.Spacing.sheet) {
                ToolkitMetric(title: "Routes", value: "\(routes.count)")
                ToolkitMetric(
                    title: "Default route",
                    value: defaultRoute?.gateway ?? "—")
                ToolkitMetric(
                    title: "Primary interface",
                    value: interfaces.report.primaryInterface ?? "—")
                Spacer()
            }
        }
    }

    private var defaultRoute: NetworkRoute? {
        let defaults = routes.filter(\.isDefault)
        if let primary = interfaces.report.primaryInterface,
            let matching = defaults.first(where: { $0.interface == primary })
        {
            return matching
        }
        return defaults.first
    }

    private var routeColumns: [AppTableColumn<NetworkRoute>] {
        [
            AppTableColumn(
                id: "destination", title: "Destination", minWidth: 150,
                value: { .text($0.destination) }
            ) { route in
                HStack(spacing: DesignToken.Spacing.tight) {
                    if route.isDefault {
                        Image(systemName: "arrow.turn.down.right")
                            .font(.caption2)
                            .foregroundColor(.accentColor)
                    }
                    Text(route.destination)
                        .font(.caption.monospaced())
                }
            },
            AppTableColumn(
                id: "gateway", title: "Gateway", minWidth: 120,
                value: { .text($0.gateway) }
            ) { route in
                Text(route.gateway)
                    .font(.caption.monospaced())
                    .foregroundColor(.secondary)
            },
            AppTableColumn(
                id: "flags", title: "Flags", minWidth: 70,
                value: { .text($0.flags) }
            ) { route in
                Text(route.flags)
                    .font(.caption.monospaced())
                    .foregroundColor(.secondary)
            },
            AppTableColumn(
                id: "interface", title: "Interface", minWidth: 70,
                value: { .text($0.interface) }
            ) { route in
                Text(route.interface)
                    .font(.caption.monospaced())
            },
            AppTableColumn(
                id: "expire", title: "Expire", minWidth: 70,
                value: { .text($0.expire) }
            ) { route in
                Text(route.expire ?? "—")
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.secondary)
            },
        ]
    }

    private var routesTable: some View {
        ToolkitCard(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    SectionLabel("Routing table")
                    Spacer()
                    Text("IPv4 · netstat -rn -f inet")
                        .font(.caption2.monospaced())
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, DesignToken.Spacing.card)
                .padding(.top, DesignToken.Spacing.medium)
                .padding(.bottom, DesignToken.Spacing.tight)

                AppTable(columns: routeColumns, rows: routes, initialKey: "destination")
                    .frame(height: min(CGFloat(routes.count) * 24 + 44, 540))
            }
        }
    }

    private var routeChangesCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.small) {
                    SectionLabel("Route changes")
                    Spacer()
                    Text(String(format: String(localized: "%lld changes"), routeChangeLog.entries.count))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                ForEach(routeChangeLog.entries) { change in
                    HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                        Image(systemName: routeChangeIcon(change.kind))
                            .font(.caption2)
                            .foregroundColor(routeChangeColor(change.kind))
                            .frame(width: DesignToken.Layout.rowIconSlot)
                        Text(verbatim: change.summary)
                            .font(.caption)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: DesignToken.Spacing.small)
                        Text(change.at.formatted(date: .omitted, time: .shortened))
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(.secondary)
                    }
                }
            }
        }
    }

    private func routeChangeIcon(_ kind: RouteTableChange.Kind) -> String {
        switch kind {
        case .added: return "plus.circle.fill"
        case .removed: return "minus.circle.fill"
        case .changed: return "arrow.right.circle.fill"
        }
    }

    private func routeChangeColor(_ kind: RouteTableChange.Kind) -> Color {
        switch kind {
        case .added: return AppPalette.ok
        case .removed: return AppPalette.danger
        case .changed: return AppPalette.warning
        }
    }

    private func loadRoutes() async {
        await monitor.loadRoutes()
    }
}
