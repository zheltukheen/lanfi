import LanFiCore
import SwiftUI
import Charts
import Accessibility

// MARK: - Shared quality components

struct QualityScoreView: View {
    let score: Int
    var compact: Bool = false

    private var color: Color {
        switch score {
        case 85...: return AppPalette.ok
        case 65..<85: return .mint
        case 40..<65: return AppPalette.warning
        default: return AppPalette.danger
        }
    }

    var body: some View {
        HStack(spacing: DesignToken.Spacing.small) {
            Text("\(score)")
                .font(compact ? .caption.bold() : Theme.Typography.heading)
                .foregroundColor(color)
                .monospacedDigit()
            if !compact {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(DesignToken.Surface.controlFill)
                        Capsule()
                            .fill(color)
                            .frame(width: max(4, geo.size.width * CGFloat(score) / 100))
                    }
                }
                .frame(height: 6)
            }
            Text(QualityGrade(score: score).label)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Quality score \(score) out of 100, \(QualityGrade(score: score).label)")
    }
}

struct ScoreRow: View {
    let label: String
    let score: Int
    var detail: String? = nil
    var showsValue: Bool = true

    private var color: Color {
        switch score {
        case 85...: return AppPalette.ok
        case 65..<85: return .mint
        case 40..<65: return AppPalette.warning
        default: return AppPalette.danger
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
            HStack {
                Text(label).font(.caption).foregroundColor(.secondary)
                Spacer()
                if let detail {
                    Text(detail).font(.caption2).foregroundColor(.secondary)
                }
                if showsValue {
                    Text("\(score)")
                        .font(.caption.bold())
                        .foregroundColor(color)
                        .monospacedDigit()
                }
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(DesignToken.Surface.border)
                    Capsule()
                        .fill(color)
                        .frame(width: max(3, geo.size.width * CGFloat(score) / 100))
                }
            }
            .frame(height: 4)
        }
    }
}

struct StatCard: View {
    let title: LocalizedStringKey
    let value: String
    var subtitle: String? = nil
    var tint: Color = .accentColor

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
            Text(value)
                .font(Theme.Typography.pageTitle)
                .foregroundColor(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            if let subtitle {
                Text(subtitle)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(DesignToken.Spacing.compact)
        .appCardSurface(radius: Theme.Radius.control, fill: Theme.Surface.panel)
    }
}

struct RecommendationCard: View {
    let recommendation: ChannelRecommendation

    private var tint: Color {
        switch recommendation.score {
        case 85...: return AppPalette.ok
        case 60..<85: return AppPalette.warning
        default: return AppPalette.danger
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            HStack {
                Text(recommendation.band.label)
                    .font(.caption.bold())
                    .foregroundColor(.secondary)
                Spacer()
                Text("Score \(recommendation.score)")
                    .font(.caption2.bold())
                    .foregroundColor(tint)
            }

            HStack(alignment: .firstTextBaseline, spacing: DesignToken.Spacing.micro) {
                Text("Ch \(recommendation.channel)")
                    .font(Theme.Typography.pageTitle)
                Text("\(recommendation.widthMHz) MHz")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }

            ScoreRow(label: "Channel quality", score: recommendation.score, showsValue: false)

            Text(LocalizedStringKey(recommendation.rationale))
                .font(.caption2)
                .foregroundColor(.secondary)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: DesignToken.Spacing.compact) {
                Label("Band-wide", systemImage: "chart.bar")
                Label("\(recommendation.overlappingCount) overlap", systemImage: "dot.radiowaves.left.and.right")
                if recommendation.isDFS {
                    Label("DFS", systemImage: "antenna.radiowaves.left.and.right")
                }
            }
            .font(.caption2)
            .foregroundColor(.secondary)
        }
        .padding(DesignToken.Spacing.medium)
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCardSurface(fill: Theme.Surface.panel)
    }
}

// MARK: - Insights panel

struct InsightsView: View {
    @ObservedObject var viewModel: AnalyzerViewModel
    @State private var occupancyBand: WiFiBand = .band24
    @AppStorage(AppSettingsKey.hideEmptyGraphs.rawValue) private var hideEmptyGraphs = false
    @AppStorage(AppSettingsKey.graphChannel.rawValue) private var showChannelGraphs = true
    @AppStorage(AppSettingsKey.graphSecurity.rawValue) private var showSecurityGraphs = true
    @AppStorage(AppSettingsKey.graphOccupancy.rawValue) private var showOccupancyGraphs = true
    /// The saved scans, loaded once. Configuration drift compares one saved
    /// configuration with the live one.
    @State private var savedSnapshots: [ScanSnapshot] = []
    /// The chosen baseline's id. Empty means the newest saved scan.
    @AppStorage(AppSettingsKey.driftBaselineSnapshot.rawValue) private var driftBaselineID = ""
    /// The baseline the picker shows. Kept apart from the stored id so a
    /// deleted snapshot reads as "no longer available" instead of an empty
    /// selection.
    @State private var baselineSelection = ""
    @State private var baselineChoiceWasDeleted = false

    private var report: AnalysisReport { viewModel.analysis }

    private var availableBands: [WiFiBand] {
        WiFiBand.allCases.filter { band in
            report.recommendationsByBand[band] != nil
        }
    }

    var body: some View {
        Group {
            if report.analyzedNetworkCount == 0 {
                emptyState
            } else {
                content
            }
        }
        .background(Theme.Surface.panel)
        .onAppear(perform: loadDriftBaseline)
        .onChange(of: savedSnapshots.map(\.id)) { _ in reconcileDriftBaseline() }
    }

    private func loadDriftBaseline() {
        guard savedSnapshots.isEmpty else { return }
        savedSnapshots = ScanSnapshotStore().load()
            .sorted { $0.createdAt > $1.createdAt }
        reconcileDriftBaseline()
    }

    /// Keeps the picker and the stored baseline in step: a chosen snapshot
    /// that no longer exists is reported instead of silently falling back.
    private func reconcileDriftBaseline() {
        let stored = driftBaselineID
        if stored.isEmpty {
            baselineSelection = ""
            baselineChoiceWasDeleted = false
            return
        }
        if savedSnapshots.contains(where: { $0.id.uuidString == stored }) {
            baselineSelection = stored
            baselineChoiceWasDeleted = false
        } else {
            baselineSelection = ""
            baselineChoiceWasDeleted = true
        }
    }

    private var emptyState: some View {
        AppEmptyState(
            icon: "sparkles",
            title: Text("Insights appear after the first scan"),
            message: Text(
                "LanFi scores every network, recommends the quietest channels and audits security.")
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var content: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                scopeBanner
                summary
                if !meshFindings.isEmpty {
                    meshSection
                }
                if !colorFindings.isEmpty {
                    bssColorSection
                }
                if !mldReport.isEmpty {
                    multiLinkSection
                }
                if !rnrEntries.isEmpty {
                    rnrSection
                }
                if !wifi7Audit.isEmpty {
                    wifi7ReadinessSection
                }
                configDriftSection
                if showChannelGraphs {
                    channelSection
                }
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 360), spacing: DesignToken.Spacing.card)],
                    alignment: .leading,
                    spacing: DesignToken.Spacing.card
                ) {
                    if showSecurityGraphs {
                        securitySection
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                    Group {
                        if showOccupancyGraphs && (!hideEmptyGraphs || !report.occupancy.isEmpty) {
                            occupancySection
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
            .padding(DesignToken.Spacing.card)
        }
    }

    private var scopeBanner: some View {
        HStack(spacing: DesignToken.Spacing.small) {
            Image(systemName: "globe")
                .foregroundColor(.accentColor)
            VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                Text("All visible networks")
                    .font(.caption.bold())
                Text("These insights cover the whole scan. Use the inspector or Protocols tab for one network.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            Spacer()
            if let connected = viewModel.connectedNetwork {
                Label(connected.displaySSID, systemImage: "wifi")
                    .font(.caption2.bold())
                    .foregroundColor(AppPalette.ok)
                    .padding(.horizontal, DesignToken.Spacing.small)
                    .padding(.vertical, DesignToken.Spacing.tight)
                    .background(DesignToken.Surface.tintFill(AppPalette.ok))
                    .clipShape(Capsule())
            } else {
                Text("No active connection")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
        }
        .padding(DesignToken.Spacing.small)
        .appCardSurface(radius: Theme.Radius.control, tint: .accentColor)
    }

    private var summary: some View {
        LazyVGrid(
            columns: [GridItem(.adaptive(minimum: 180), spacing: DesignToken.Spacing.compact)],
            spacing: DesignToken.Spacing.compact
        ) {
            StatCard(
                title: "Networks",
                value: "\(report.analyzedNetworkCount)",
                subtitle: "\(viewModel.networks.count) visible after filters"
            )
            StatCard(
                title: "Average quality",
                value: "\(report.averageQuality)",
                subtitle: QualityGrade(score: report.averageQuality).label,
                tint: report.averageQuality >= 65 ? AppPalette.ok : AppPalette.warning
            )
            StatCard(
                title: "Security findings",
                value: "\(report.securityFindings.count)",
                subtitle: "\(report.criticalFindingCount) critical",
                tint: report.criticalFindingCount > 0 ? AppPalette.danger : AppPalette.ok
            )
            StatCard(
                title: "Quietest 5 GHz",
                value: bestLabel(for: .band5),
                subtitle: "Band-wide estimate"
            )
        }
    }

    private var meshFindings: [MeshFinding] {
        MeshScanner.findings(in: viewModel.allNetworks)
    }

    private var colorFindings: [BssColorFinding] {
        BssColorAudit.findings(in: viewModel.allNetworks)
    }

    /// Colours are identities, not measurements. The card repeats that limit so
    /// a repeated colour is never read as interference.
    private var bssColorSection: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            Text("BSS color")
                .font(Theme.Typography.cardTitle)
            Text("Colors read from the HE Operation element. A repeated color is not interference.")
                .font(.caption)
                .foregroundColor(.secondary)

            VStack(spacing: 0) {
                ForEach(colorFindings.prefix(6)) { finding in
                    if finding.id != colorFindings.prefix(6).first?.id { Divider() }
                    HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                        Image(systemName: finding.kind == .sameColor ? "paintpalette" : "paintpalette.fill")
                            .foregroundColor(finding.kind == .sameColor ? AppPalette.warning : .secondary)
                            .frame(width: DesignToken.Layout.rowIconSlot)
                        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                            Text(finding.detail)
                                .font(.caption)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(finding.bssids.joined(separator: ", "))
                                .font(Theme.Typography.codeCaption)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                    }
                    .padding(.vertical, DesignToken.Spacing.tight)
                }
            }
            .padding(.horizontal, DesignToken.Spacing.compact)
            .appCardSurface(radius: Theme.Radius.control, fill: Theme.Surface.panel)
        }
    }

    /// What the scan says about repeaters and mesh nodes. No field proves a
    /// repeater, so every row states the confidence and what it cannot prove.
    private var meshSection: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            Text("Repeaters and mesh")
                .font(Theme.Typography.cardTitle)
            Text("Read from beacon data only. Each row says how strong the evidence is.")
                .font(.caption)
                .foregroundColor(.secondary)

            VStack(spacing: 0) {
                ForEach(meshFindings.prefix(6)) { finding in
                    if finding.id != meshFindings.prefix(6).first?.id { Divider() }
                    HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                        Image(systemName: meshIcon(for: finding.kind))
                            .foregroundColor(meshTint(for: finding.confidence))
                            .frame(width: DesignToken.Layout.rowIconSlot)
                        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                            Text(finding.detail)
                                .font(.caption)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(finding.bssids.joined(separator: ", "))
                                .font(Theme.Typography.codeCaption)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        AppBadge(
                            text: finding.confidence.title,
                            color: meshTint(for: finding.confidence), style: .pill)
                    }
                    .padding(.vertical, DesignToken.Spacing.tight)
                }
            }
            .padding(.horizontal, DesignToken.Spacing.compact)
            .appCardSurface(radius: Theme.Radius.control, fill: Theme.Surface.panel)
        }
    }

    private func meshTint(for confidence: MeshFinding.Confidence) -> Color {
        switch confidence {
        case .strong: return AppPalette.warning
        case .moderate: return AppPalette.info
        case .weak: return .secondary
        }
    }

    private func meshIcon(for kind: MeshFinding.Kind) -> String {
        switch kind {
        case .repeaterName: return "arrow.triangle.branch"
        case .hiddenBackhaul: return "eye.slash"
        case .loadedBackhaul: return "waveform.path.ecg"
        case .transitionAsymmetry: return "arrow.left.arrow.right"
        case .sharedMAC: return "questionmark.diamond"
        }
    }

    // MARK: - Multi-link and 6 GHz topology

    private var mldReport: APMLDGraphReport {
        APMLDGraph.report(networks: viewModel.allNetworks)
    }

    private var rnrEntries: [RNRMapEntry] {
        RNRMap.sixGHzEntries(in: viewModel.allNetworks)
    }

    private var wifi7Audit: WiFi7ReadinessReport {
        WiFi7ReadinessAudit.report(networks: viewModel.allNetworks)
    }

    /// What the beacons advertise and what this scan can actually see. The
    /// numbers are beacon facts, never a claim about this Mac's live link.
    private var wifi7ReadinessSection: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            Text("Wi-Fi 7 readiness")
                .font(Theme.Typography.cardTitle)
            Text(
                "Read from beacon elements only. Advertised capability is not a measurement of this Mac's link."
            )
            .font(.caption)
            .foregroundColor(.secondary)

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 150), spacing: DesignToken.Spacing.compact)],
                spacing: DesignToken.Spacing.compact
            ) {
                StatCard(
                    title: "Wi-Fi 7 radios", value: "\(wifi7Audit.wiFi7Radios)",
                    tint: wifi7Audit.wiFi7Radios > 0 ? AppPalette.info : .secondary)
                StatCard(
                    title: "6 GHz visible", value: "\(wifi7Audit.sixGHzVisible)",
                    tint: wifi7Audit.sixGHzVisible > 0 ? AppPalette.ok : .secondary)
                StatCard(
                    title: "6 GHz in RNR", value: "\(wifi7Audit.sixGHzAdvertised)",
                    tint: wifi7Audit.sixGHzUnseen > 0 ? AppPalette.warning : .secondary)
                StatCard(
                    title: "Multi-link APs", value: "\(wifi7Audit.multiLinkGroups)",
                    tint: wifi7Audit.multiLinkGroups > 0 ? AppPalette.info : .secondary)
                StatCard(
                    title: "320 MHz advertised", value: "\(wifi7Audit.wide320Advertised)",
                    tint: wifi7Audit.wide320Advertised > 0 ? AppPalette.info : .secondary)
            }

            VStack(spacing: 0) {
                ForEach(wifi7Audit.findings) { finding in
                    if finding.id != wifi7Audit.findings.first?.id { Divider() }
                    HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                        Image(systemName: wifi7Icon(for: finding.kind))
                            .foregroundColor(wifi7Tint(for: finding.kind))
                            .frame(width: DesignToken.Layout.rowIconSlot)
                        Text(finding.text)
                            .font(.caption)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                    }
                    .padding(.vertical, DesignToken.Spacing.tight)
                }
            }
            .padding(.horizontal, DesignToken.Spacing.compact)
            .appCardSurface(radius: Theme.Radius.control, fill: Theme.Surface.panel)
        }
    }

    private func wifi7Icon(for kind: WiFi7ReadinessFinding.Kind) -> String {
        switch kind {
        case .unseenSixGHz: return "antenna.radiowaves.left.and.right"
        case .visibleSixGHz: return "checkmark.circle"
        case .multiLink: return "link"
        case .wide320: return "arrow.left.and.right"
        case .linkConflict: return "exclamationmark.triangle"
        case .none: return "info.circle"
        }
    }

    private func wifi7Tint(for kind: WiFi7ReadinessFinding.Kind) -> Color {
        switch kind {
        case .unseenSixGHz, .linkConflict: return AppPalette.warning
        case .visibleSixGHz: return AppPalette.ok
        case .multiLink, .wide320: return AppPalette.info
        case .none: return .secondary
        }
    }

    private var driftReport: ConfigDriftReport? {
        guard
            let baseline = ConfigDriftReport.baseline(
                in: savedSnapshots, id: driftBaselineID)
        else { return nil }
        return ConfigDriftReport.build(baseline: baseline, current: viewModel.allNetworks)
    }

    /// The links of one AP MLD. A beacon lists only the other links, so the row
    /// says what is advertised and what the scan can see, never which link the
    /// Mac uses.
    private var multiLinkSection: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            Text("Multi-link APs")
                .font(Theme.Typography.cardTitle)
            Text("Read from the Multi-Link element. A scan sees beacons, not the link your Mac uses.")
                .font(.caption)
                .foregroundColor(.secondary)

            VStack(spacing: 0) {
                ForEach(mldReport.groups.prefix(4)) { group in
                    if group.id != mldReport.groups.prefix(4).first?.id { Divider() }
                    VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                        HStack(spacing: DesignToken.Spacing.small) {
                            Text(group.ssid.isEmpty ? String(localized: "Hidden network") : group.ssid)
                                .font(.caption.bold())
                            Spacer()
                            Text(String(format: String(localized: "AP MLD %@"), group.apMLD))
                                .font(Theme.Typography.codeCaption)
                                .foregroundColor(.secondary)
                        }
                        ForEach(group.links) { link in
                            HStack(spacing: DesignToken.Spacing.small) {
                                Image(systemName: "link")
                                    .foregroundColor(link.seenNow ? AppPalette.ok : .secondary)
                                    .frame(width: DesignToken.Layout.rowIconSlot)
                                Text(link.title)
                                    .font(.caption)
                                Text(link.bssid)
                                    .font(Theme.Typography.codeCaption)
                                    .foregroundColor(.secondary)
                                Spacer()
                                if let channel = link.channel {
                                    Text("Ch \(channel)")
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                }
                                if let signal = link.signal {
                                    Text("\(signal) dBm")
                                        .font(.caption2)
                                        .foregroundColor(.secondary)
                                        .monospacedDigit()
                                }
                                AppBadge(
                                    text: link.seenNow
                                        ? String(localized: "Seen now")
                                        : String(localized: "Not in this scan"),
                                    color: link.seenNow ? AppPalette.ok : .secondary,
                                    style: .pill)
                            }
                        }
                    }
                    .padding(.vertical, DesignToken.Spacing.tight)
                }
            }
            .padding(.horizontal, DesignToken.Spacing.compact)
            .appCardSurface(radius: Theme.Radius.control, fill: Theme.Surface.panel)

            ForEach(mldReport.conflicts) { conflict in
                HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(AppPalette.warning)
                        .frame(width: DesignToken.Layout.rowIconSlot)
                    Text(conflict.detail)
                        .font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                }
                .padding(DesignToken.Spacing.compact)
                .appCardSurface(radius: Theme.Radius.control, tint: AppPalette.warning)
            }
        }
    }

    /// 6 GHz radios that 2.4 and 5 GHz beacons point at. A neighbour report is
    /// an advertisement, so an unseen neighbour stays unmeasured.
    private var rnrSection: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            Text("6 GHz neighbours from RNR")
                .font(Theme.Typography.cardTitle)
            Text(
                "Advertised by 2.4 and 5 GHz beacons. A neighbour report is not a coverage measurement, and a short SSID is a hash, not the SSID."
            )
            .font(.caption)
            .foregroundColor(.secondary)

            VStack(spacing: 0) {
                ForEach(rnrEntries.prefix(6)) { entry in
                    if entry.id != rnrEntries.prefix(6).first?.id { Divider() }
                    HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                        Image(systemName: "antenna.radiowaves.left.and.right")
                            .foregroundColor(entry.isVisible ? AppPalette.ok : .secondary)
                            .frame(width: DesignToken.Layout.rowIconSlot)
                        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                            Text(
                                String(
                                    format: String(localized: "%@ advertises %@ on channel %lld"),
                                    entry.reportingSSID, bandLegendTitle(.band6),
                                    entry.neighbor.channel)
                            )
                            .font(.caption)
                            .fixedSize(horizontal: false, vertical: true)
                            if let bssid = entry.neighbor.bssid {
                                Text(bssid)
                                    .font(Theme.Typography.codeCaption)
                                    .foregroundColor(.secondary)
                            }
                        }
                        Spacer()
                        Text(
                            entry.visibleSignal.map { "\($0) dBm" }
                                ?? String(localized: "Not in this scan")
                        )
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    }
                    .padding(.vertical, DesignToken.Spacing.tight)
                }
            }
            .padding(.horizontal, DesignToken.Spacing.compact)
            .appCardSurface(radius: Theme.Radius.control, fill: Theme.Surface.panel)
        }
    }

    /// Configuration drift against the newest saved scan. Signal is left out on
    /// purpose: only what someone changed on the access point is listed.
    private var configDriftSection: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            HStack {
                Text("Configuration drift")
                    .font(Theme.Typography.cardTitle)
                Spacer()
                if let report = driftReport, report.regressionCount > 0 {
                    AppBadge(
                        text: String(localized: "Regression"), color: AppPalette.danger,
                        style: .pill)
                }
            }
            Text("Compared with a saved scan. Signal strength is not a configuration change.")
                .font(.caption)
                .foregroundColor(.secondary)

            if savedSnapshots.count > 1 {
                Picker(
                    "Baseline scan",
                    selection: Binding(
                        get: { baselineSelection },
                        set: { value in
                            baselineSelection = value
                            baselineChoiceWasDeleted = false
                            driftBaselineID = value
                        })
                ) {
                    Text("Newest saved scan").tag("")
                    ForEach(savedSnapshots) { snapshot in
                        Text(
                            String(
                                format: String(localized: "%@ · %@"), snapshot.label,
                                snapshot.createdAt.formatted(
                                    date: .abbreviated, time: .shortened))
                        )
                        .tag(snapshot.id.uuidString)
                    }
                }
                .font(.caption)
            }

            if let report = driftReport {
                Text(
                    String(
                        format: String(localized: "Baseline: %@ · %@"), report.baselineLabel,
                        report.baselineCreatedAt.formatted(date: .abbreviated, time: .shortened))
                )
                .font(.caption2)
                .foregroundColor(.secondary)

                if report.isClean {
                    HStack(spacing: DesignToken.Spacing.small) {
                        Image(systemName: "checkmark.shield.fill")
                            .foregroundColor(AppPalette.ok)
                        Text(
                            String(
                                format: String(localized: "No configuration changes since %@."),
                                report.baselineLabel)
                        )
                        .font(.caption)
                        Spacer()
                    }
                    .padding(DesignToken.Spacing.compact)
                    .appCardSurface(radius: Theme.Radius.control, tint: AppPalette.ok)
                } else {
                    VStack(spacing: 0) {
                        ForEach(report.changes.prefix(6)) { change in
                            if change.id != report.changes.prefix(6).first?.id { Divider() }
                            HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                                Image(
                                    systemName: change.isRegression
                                        ? "arrow.down.circle.fill" : "arrow.triangle.2.circlepath"
                                )
                                .foregroundColor(change.isRegression ? AppPalette.danger : .secondary)
                                .frame(width: DesignToken.Layout.rowIconSlot)
                                VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                                    Text("\(change.ssid) · \(change.title)")
                                        .font(.caption.bold())
                                    Text("\(change.from) → \(change.to)")
                                        .font(.caption)
                                        .foregroundColor(.secondary)
                                }
                                Spacer()
                                Text(change.bssid)
                                    .font(Theme.Typography.codeCaption)
                                    .foregroundColor(.secondary)
                            }
                            .padding(.vertical, DesignToken.Spacing.tight)
                        }
                    }
                    .padding(.horizontal, DesignToken.Spacing.compact)
                    .appCardSurface(radius: Theme.Radius.control, fill: Theme.Surface.panel)
                }
            } else if baselineChoiceWasDeleted {
                HStack(spacing: DesignToken.Spacing.small) {
                    Image(systemName: "exclamationmark.triangle").foregroundColor(AppPalette.warning)
                    Text("The chosen baseline scan is no longer available. Pick another saved scan.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                }
                .padding(DesignToken.Spacing.compact)
                .appCardSurface(radius: Theme.Radius.control, tint: AppPalette.warning)
            } else {
                HStack(spacing: DesignToken.Spacing.small) {
                    Image(systemName: "camera").foregroundColor(.secondary)
                    Text("Save a scan to check configuration drift later.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Spacer()
                }
                .padding(DesignToken.Spacing.compact)
                .appCardSurface(radius: Theme.Radius.control, fill: Theme.Surface.panel)
            }
        }
    }

    private var channelSection: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            Text("Quiet channels by band")
                .font(Theme.Typography.cardTitle)
            Text(
                "Band-wide spectrum estimate, weighted by overlapping airtime, signal strength and channel utilization. It is not advice for one router; open a network to see advice for that access point."
            )
            .font(.caption)
            .foregroundColor(.secondary)

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 220), spacing: DesignToken.Spacing.compact)],
                alignment: .leading,
                spacing: DesignToken.Spacing.compact
            ) {
                ForEach(availableBands, id: \.self) { band in
                    if let best = report.bestChannel(for: band) {
                        RecommendationCard(recommendation: best)
                    }
                }
                if availableBands.isEmpty {
                    Text("No channel data available.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    /// Networks the audit actually read. A network with a security description
    /// counts as audited; an empty scan has nothing to audit.
    private var auditedNetworkCount: Int {
        viewModel.allNetworks.filter { !$0.security.trimmingCharacters(in: .whitespaces).isEmpty }
            .count
    }

    private var securitySection: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            Text("Security Audit")
                .font(Theme.Typography.cardTitle)

            if report.securityFindings.isEmpty {
                if auditedNetworkCount == 0 {
                    HStack(spacing: DesignToken.Spacing.small) {
                        Image(systemName: "questionmark.circle").foregroundColor(.secondary)
                        Text("No security data in this scan, so nothing was audited.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    .padding(DesignToken.Spacing.compact)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .appCardSurface(radius: Theme.Radius.control, fill: Theme.Surface.panel)
                } else {
                    HStack(spacing: DesignToken.Spacing.small) {
                        Image(systemName: "checkmark.shield.fill").foregroundColor(AppPalette.ok)
                        Text("No security issues detected in this scan.")
                            .font(.caption)
                    }
                    .padding(DesignToken.Spacing.compact)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .appCardSurface(radius: Theme.Radius.control, tint: AppPalette.ok)
                }
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(findingGroups.prefix(5).enumerated()), id: \.element.id) { index, group in
                        if index > 0 { Divider() }
                        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                            Image(systemName: icon(for: group.severity))
                                .foregroundColor(group.severity.color)
                                .frame(width: DesignToken.Layout.rowIconSlot)
                            VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                                Text(group.title)
                                    .font(.caption.bold())
                                Text(group.subtitle)
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                    .lineLimit(2)
                            }
                            Spacer()
                            Text("\(group.count)")
                                .font(.caption2.bold())
                                .foregroundColor(group.severity.color)
                                .padding(.horizontal, DesignToken.Spacing.tight)
                                .padding(.vertical, DesignToken.Spacing.hairline)
                                .background(group.severity.color.opacity(0.12))
                                .clipShape(Capsule())
                        }
                        .padding(.vertical, DesignToken.Spacing.tight)
                    }
                }
                .padding(.horizontal, DesignToken.Spacing.compact)
                .appCardSurface(
                    radius: Theme.Radius.control, fill: Theme.Surface.panel)
            }
        }
    }

    private struct FindingGroup: Identifiable {
        let id: String
        let title: String
        let subtitle: String
        let severity: IssueSeverity
        let count: Int
    }

    private var findingGroups: [FindingGroup] {
        let grouped = Dictionary(grouping: report.securityFindings) { "\($0.severity.rawValue)-\($0.title)" }
        return grouped.values.compactMap { findings in
            guard let first = findings.first else { return nil }
            let names = Array(Set(findings.map(\.ssid))).sorted()
            let subtitle: String
            if findings.count == 1 {
                subtitle = "\(first.ssid) — \(first.detail)"
            } else {
                subtitle =
                    "\(names.prefix(3).joined(separator: ", "))\(names.count > 3 ? " + more" : "") — \(first.detail)"
            }
            return FindingGroup(
                id: "\(first.severity.rawValue)-\(first.title)",
                title: first.title,
                subtitle: subtitle,
                severity: first.severity,
                count: findings.count
            )
        }
        .sorted {
            if $0.severity != $1.severity { return $0.severity > $1.severity }
            return $0.count > $1.count
        }
    }

    private var occupancySection: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            HStack {
                Text("Channel Occupancy")
                    .font(Theme.Typography.cardTitle)
                Spacer()
                Picker("Band", selection: $occupancyBand) {
                    ForEach(availableBands, id: \.self) { band in
                        Text(band.label).tag(band)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(minWidth: 120, idealWidth: 170, maxWidth: 220)
                .controlSize(.small)
            }

            let data = report.occupancy.filter { $0.band == occupancyBand }
            if data.isEmpty {
                Text("No networks observed in \(occupancyBand.label).")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                Chart(data) { item in
                    BarMark(
                        x: .value("Channel", item.channel),
                        y: .value("Networks", item.networkCount)
                    )
                    .foregroundStyle(AppPalette.band(item.band))
                    .cornerRadius(Theme.Radius.badge)
                    .annotation(position: .top) {
                        if item.networkCount > 1 {
                            Text("\(item.networkCount)")
                                .font(DesignToken.Typography.annotation)
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 8)) { value in
                        AxisValueLabel {
                            if let channel = value.as(Int.self) {
                                Text("\(channel)").font(.caption2)
                            }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { value in
                        AxisGridLine(stroke: ChartStyle.gridStroke)
                            .foregroundStyle(ChartStyle.gridColor)
                        AxisValueLabel {
                            if let count = value.as(Int.self) {
                                Text("\(count)")
                                    .font(ChartStyle.axisLabelFont)
                                    .foregroundColor(ChartStyle.axisLabelColor)
                            }
                        }
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityChartDescriptor(OccupancyDescriptor(rows: data, band: occupancyBand))
                .accessibilityLabel("Channel occupancy for \(occupancyBand.label)")
                .accessibilityValue(
                    data.map { "channel \($0.channel): \($0.networkCount) networks" }.joined(separator: ", ")
                )
                .frame(height: 150)
            }
        }
        .padding(DesignToken.Spacing.compact)
        .appCardSurface(radius: Theme.Radius.control, fill: Theme.Surface.panel)
    }

    private func bestLabel(for band: WiFiBand) -> String {
        guard let best = report.bestChannel(for: band) else { return "—" }
        return "Ch \(best.channel)"
    }

    // Band colour comes from AppPalette.band(band), the one measured role.

    private func icon(for severity: IssueSeverity) -> String {
        switch severity {
        case .critical: return "xmark.octagon.fill"
        case .warning: return "exclamationmark.triangle.fill"
        case .info: return "info.circle.fill"
        }
    }
}

private struct OccupancyDescriptor: AXChartDescriptorRepresentable {
    let rows: [ChannelOccupancy]
    let band: WiFiBand

    func makeChartDescriptor() -> AXChartDescriptor {
        let channels = rows.map(\.channel)
        let maxChannel = max(channels.max() ?? 1, 1)
        let minChannel = min(channels.min() ?? 1, maxChannel)
        let maxCount = max(rows.map(\.networkCount).max() ?? 1, 1)
        let xAxis = AXNumericDataAxisDescriptor(
            title: "Channel",
            range: Double(minChannel)...Double(maxChannel),
            gridlinePositions: []
        ) { value in "Channel \(Int(value))" }
        let yAxis = AXNumericDataAxisDescriptor(
            title: "Networks",
            range: 0...Double(maxCount),
            gridlinePositions: []
        ) { value in "\(Int(value)) networks" }
        let points = rows.accessibilityPoints().map { row in
            AXDataPoint(
                x: Double(row.channel),
                y: Double(row.networkCount),
                label: "Channel \(row.channel), \(row.networkCount) networks"
            )
        }
        return AXChartDescriptor(
            title: "Channel occupancy",
            summary: "\(band.label), \(rows.count) channels",
            xAxis: xAxis,
            yAxis: yAxis,
            additionalAxes: [],
            series: [AXDataSeriesDescriptor(name: band.label, isContinuous: false, dataPoints: points)]
        )
    }
}
