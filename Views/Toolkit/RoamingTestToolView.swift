import AppKit
import SwiftUI
import LanFiCore

/// Roaming test MVP (P1.2): what the connected BSSID advertises (802.11k/v/r),
/// how the client has moved between BSSIDs, and whether it is sticky or should
/// be band-steered.
struct RoamingTestToolView: View {
    @ObservedObject var analyzer: AnalyzerViewModel
    @ObservedObject private var session: RoamingTestSession
    @ObservedObject private var probe: RoamPingProbe
    @State private var copyFailed = false
    @State private var copied = false

    init(analyzer: AnalyzerViewModel) {
        self.analyzer = analyzer
        let session = RoamingTestSession.shared
        _session = ObservedObject(wrappedValue: session)
        _probe = ObservedObject(wrappedValue: session.probe)
    }

    private var gateway: String? { session.frozen == nil ? probe.gateway : session.frozen?.gateway }

    private var walkStart: Date? { session.walkStart }

    private var history: [MonitorSample] {
        #if DEBUG
            if DemoData.isEnabled, let start = walkStart {
                return analyzer.allNetworks.prefix(2).map { MonitorSample(network: $0, at: start) }
            }
        #endif
        return analyzer.monitor.samples
    }

    private var samples: [MonitorSample] {
        session.frozen?.samples ?? session.window(history, at: \.at)
    }

    private var probes: [RoamProbeSample] {
        session.frozen?.probes ?? session.window(probe.samples, at: \.at)
    }

    private var assessment: RoamingAssessment? {
        RoamingAnalyzer.assess(
            connected: session.frozen == nil ? analyzer.connectedNetwork : session.frozen?.connected,
            visible: session.frozen?.visible ?? analyzer.allNetworks,
            samples: samples,
            probes: probes
        )
    }

    private var roamEvents: [MonitorEvent] {
        let events = session.frozen?.events ?? session.window(analyzer.monitor.events, at: \.at)
        return events.filter { $0.kind == .roamed || $0.kind == .roamingFailure }.suffix(20)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                controls
                if copyFailed {
                    ToolkitErrorBanner(message: String(localized: "Failed"))
                } else if copied {
                    Text("Copied").font(.caption).foregroundColor(.secondary)
                }
                if let assessment {
                    currentLink(assessment)
                    measuredImpact(assessment)
                    capabilities(assessment)
                    verdicts(assessment)
                    transitions(assessment)
                } else {
                    ToolkitEmptyState(
                        icon: "wifi.slash",
                        title: "No connected network",
                        message:
                            "Join a Wi-Fi network to see its roaming capabilities and BSSID transitions."
                    )
                }
                if assessment == nil, !samples.isEmpty {
                    Label(
                        String(localized: "History") + " · " + String(samples.count) + " "
                            + String(localized: "Samples"),
                        systemImage: "clock.arrow.circlepath"
                    )
                    .font(.caption).foregroundColor(.secondary)
                }
                handoffLogView
                events
            }
            .appContentPadding()
        }
    }

    private var controls: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            HStack(spacing: DesignToken.Spacing.compact) {
                if let walkStart {
                    let start = walkStart.formatted(date: .abbreviated, time: .standard)
                    let end = session.frozen?.end.formatted(date: .abbreviated, time: .standard)
                    StatusPill(
                        text: end.map { start + " – " + $0 } ?? start, tone: session.walking ? .running : .neutral)
                }
                Text(String(localized: "Samples") + " · " + String(samples.count))
                    .font(.caption).foregroundColor(.secondary)
                if let gateway {
                    Text(verbatim: gateway + " · " + String(localized: "Probes") + " · " + String(probes.count))
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.secondary)
                }
            }
            HStack(spacing: DesignToken.Spacing.compact) {
                AppButton("Copy as text", systemImage: "doc.on.doc", isEnabled: !samples.isEmpty) {
                    let report = session.reportText(samples: samples, assessment: assessment)
                    #if DEBUG
                        if DemoData.isEnabled {
                            let pasteboard = NSPasteboard.withUniqueName()
                            defer { pasteboard.releaseGlobally() }
                            copied =
                                Clipboard.copy(report, to: pasteboard)
                                && pasteboard.string(forType: .string) == report
                            copyFailed = !copied
                            return
                        }
                    #endif
                    copied = Clipboard.copy(report)
                    copyFailed = !copied
                }
                AppButton(
                    probe.isRunning ? "Stop Loss Probe" : "Start Loss Probe",
                    systemImage: probe.isRunning ? "stop.circle" : "waveform.path.ecg",
                    tone: probe.isRunning ? .quiet : .secondary
                ) {
                    if probe.isRunning {
                        probe.stop()
                    } else {
                        probe.start()
                    }
                }
                AppButton(session.walking ? "Stop" : "Start Walk Test", systemImage: "figure.walk") {
                    copied = false
                    copyFailed = false
                    if session.walking {
                        session.finish(
                            samples: history, events: analyzer.monitor.events,
                            connected: analyzer.connectedNetwork, visible: analyzer.allNetworks)
                    } else {
                        session.startWalk()
                    }
                }
                AppButton(
                    "Use all history", systemImage: "clock.arrow.circlepath", tone: .quiet,
                    isEnabled: walkStart != nil && !session.walking
                ) {
                    copied = false
                    copyFailed = false
                    session.useAllHistory()
                }
            }
        }
    }

    private func currentLink(_ assessment: RoamingAssessment) -> some View {
        ResultHeader(
            title: Text(verbatim: assessment.ssid),
            subtitle: Text(verbatim: assessment.bssid),
            glyph: .symbol("wifi", AppPalette.quality(quality(for: assessment.rssi))),
            details: {
                Text(verbatim: "\(assessment.rssi) dBm")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            },
            trailing: {
                VStack(alignment: .trailing, spacing: DesignToken.Spacing.tight) {
                    StatusPill(
                        text: assessment.transitions.isEmpty
                            ? String(localized: "No transitions recorded")
                            : String(localized: "Recorded failures") + " · " + String(assessment.failureCount),
                        tone: assessment.failureCount == 0 ? .neutral : .bad)
                    if let last = assessment.lastRoamAt {
                        Text(last.formatted(date: .abbreviated, time: .standard))
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
            }
        )
    }

    private func measuredImpact(_ assessment: RoamingAssessment) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack {
                    SectionLabel("Measured roam impact")
                    Spacer()
                    StatusPill(
                        text: session.frozen != nil
                            ? String(localized: "History")
                            : probe.isRunning ? "Probing \(probe.gateway ?? "gateway")" : "Probe off",
                        tone: session.frozen == nil && probe.isRunning ? .running : .neutral)
                }
                if let gateway {
                    HStack(spacing: DesignToken.Spacing.section) {
                        ToolkitMetric(
                            title: "Gateway", value: gateway)
                        ToolkitMetric(
                            title: "Loss",
                            value: averageLoss(assessment).map {
                                String(format: "%.0f%%", $0)
                            } ?? "—",
                            tint: averageLoss(assessment).map { $0 > 0 ? AppPalette.warning : AppPalette.ok }
                                ?? .secondary)
                        ToolkitMetric(
                            title: "Reconnect",
                            value: worstReconnect(assessment).map { "\($0) ms" } ?? "—",
                            tint: worstReconnect(assessment).map { $0 > 1_000 ? AppPalette.warning : AppPalette.ok }
                                ?? .secondary)
                        ToolkitMetric(
                            title: "Roams measured",
                            value: "\(assessment.impacts.count)")
                        Spacer()
                    }
                    Text(
                        "Start the loss probe before a walk. It pings the gateway once a second and attaches loss and reconnect time to each BSSID change in this window."
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                } else {
                    Text("Not measured")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
    }

    private func averageLoss(_ assessment: RoamingAssessment) -> Double? {
        guard !assessment.impacts.isEmpty else { return nil }
        return assessment.impacts.map(\.packetLossPercent).reduce(0, +)
            / Double(assessment.impacts.count)
    }

    private func worstReconnect(_ assessment: RoamingAssessment) -> Int? {
        assessment.impacts.compactMap(\.reconnectMilliseconds).max()
    }

    private func capabilities(_ assessment: RoamingAssessment) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack {
                    SectionLabel("Advertised capabilities")
                    Spacer()
                    StatusPill(
                        text: assessment.capabilities.summary,
                        tone: assessment.capabilities.supportedCount > 0 ? .good : .warning)
                }
                HStack(spacing: DesignToken.Spacing.section) {
                    ToolkitMetric(
                        title: "802.11r", value: assessment.capabilities.fastTransition ? "Yes" : "No",
                        tint: assessment.capabilities.fastTransition ? AppPalette.ok : .secondary)
                    ToolkitMetric(
                        title: "802.11k", value: assessment.capabilities.radioMeasurements ? "Yes" : "No",
                        tint: assessment.capabilities.radioMeasurements ? AppPalette.ok : .secondary)
                    ToolkitMetric(
                        title: "802.11v", value: assessment.capabilities.bssTransition ? "Yes" : "No",
                        tint: assessment.capabilities.bssTransition ? AppPalette.ok : .secondary)
                    Spacer()
                }
                Text(
                    "Without 802.11k/v the client scans on its own and decides when to roam; without 802.11r the handshake is repeated on every move."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
            }
        }
    }

    private func verdicts(_ assessment: RoamingAssessment) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                SectionLabel("Verdicts")
                if assessment.verdicts.isEmpty {
                    HStack(spacing: DesignToken.Spacing.micro) {
                        Image(systemName: "checkmark.circle").foregroundColor(AppPalette.ok)
                        Text("The client is on a reasonable BSSID for this signal level.")
                            .font(.caption)
                    }
                } else {
                    ForEach(assessment.verdicts) { verdict in
                        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                            Image(systemName: icon(for: verdict.kind))
                                .foregroundColor(verdict.kind.color)
                            VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                                Text(verdict.title).font(.caption.bold())
                                Text(verdict.detail)
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
        }
    }

    private func transitions(_ assessment: RoamingAssessment) -> some View {
        ToolkitCard(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    SectionLabel("BSSID transitions")
                    Spacer()
                    Text("\(assessment.transitions.count)")
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, DesignToken.Spacing.card)
                .padding(.top, DesignToken.Spacing.medium)
                .padding(.bottom, DesignToken.Spacing.tight)

                if assessment.transitions.isEmpty {
                    Text("No BSSID changes in the window yet. Start a walk test and move around the coverage area.")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .padding(.horizontal, DesignToken.Spacing.card)
                        .padding(.bottom, DesignToken.Spacing.card)
                } else {
                    AppTable(
                        columns: [
                            AppTableColumn(
                                id: "when", title: "When", minWidth: 90,
                                value: { .number($0.at.timeIntervalSince1970) }
                            ) { transition in
                                Text(
                                    transition.at.formatted(date: .omitted, time: .standard)
                                )
                                .font(.caption2)
                            },
                            AppTableColumn(
                                id: "from", title: "From", minWidth: 130,
                                value: { .text($0.fromBSSID) }
                            ) { transition in
                                Text(transition.fromBSSID).font(.caption2.monospaced())
                            },
                            AppTableColumn(
                                id: "to", title: "To", minWidth: 130,
                                value: { .text($0.toBSSID) }
                            ) { transition in
                                Text(transition.toBSSID).font(.caption2.monospaced())
                            },
                            AppTableColumn(
                                id: "signal", title: "Signal", minWidth: 140,
                                value: { .number($0.rssiAfter) }
                            ) { transition in
                                Text("\(transition.rssiBefore) → \(transition.rssiAfter) dBm")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundColor(
                                        transition.isFailure ? AppPalette.danger : .secondary)
                            },
                            AppTableColumn(
                                id: "loss", title: "Loss", minWidth: 70,
                                value: { .number(assessment.impact(for: $0)?.packetLossPercent ?? -1) }
                            ) { transition in
                                let loss = assessment.impact(for: transition)?.packetLossPercent
                                Text(loss.map { String(format: "%.0f%%", $0) } ?? "—")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundColor((loss ?? 0) > 0 ? AppPalette.warning : .secondary)
                            },
                            AppTableColumn(
                                id: "reconnect", title: "Reconnect", minWidth: 90,
                                value: { .number(Double(assessment.impact(for: $0)?.reconnectMilliseconds ?? -1)) }
                            ) { transition in
                                let reconnect = assessment.impact(for: transition)?.reconnectMilliseconds
                                Text(reconnect.map { "\($0) ms" } ?? "—")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundColor((reconnect ?? 0) > 1_000 ? AppPalette.warning : .secondary)
                            },
                        ],
                        rows: Array(assessment.transitions.suffix(20)),
                        initialKey: "when", ascending: false
                    )
                    .frame(
                        height: ToolkitTableHeight.rows(
                            min(assessment.transitions.count, 20), row: 26, header: 36,
                            minimum: 170, maximum: 300))
                }
            }
        }
    }

    private var handoffLog: CorridorHandoffLog {
        CorridorHandoffLog.build(samples: samples)
    }

    /// The walk as a handoff sequence. Apple's own roaming decision starts near
    /// −75 dBm, so the card says the log is Mac behaviour, not a phone's.
    private var handoffLogView: some View {
        let log = handoffLog
        return ToolkitCard(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    SectionLabel("Corridor handoff log")
                    Spacer()
                    if let typical = log.typicalHandoffRSSI, !log.isEmpty {
                        Text(
                            String(
                                format: String(localized: "%lld handoffs · typical handoff %lld dBm"),
                                log.steps.count, typical)
                        )
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.secondary)
                    }
                }
                .padding(.horizontal, DesignToken.Spacing.card)
                .padding(.top, DesignToken.Spacing.medium)
                .padding(.bottom, DesignToken.Spacing.tight)

                Text(
                    "Each BSSID change inside one SSID. A move to another SSID starts a new run. A Mac roams near −75 dBm and a phone near −70 dBm, so this is Mac behaviour."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, DesignToken.Spacing.card)
                .padding(.bottom, DesignToken.Spacing.tight)

                if log.isEmpty {
                    Text(
                        "No BSSID change yet. Start a walk test and move through the coverage area."
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, DesignToken.Spacing.card)
                } else {
                    ForEach(log.steps.prefix(12)) { step in
                        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                            Image(
                                systemName: step.isWeakLanding
                                    ? "exclamationmark.triangle.fill"
                                    : "arrow.triangle.2.circlepath"
                            )
                            .foregroundColor(step.isWeakLanding ? AppPalette.danger : .secondary)
                            VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                                Text("\(step.fromBSSID) → \(step.toBSSID)")
                                    .font(.caption2.monospaced())
                                Text(
                                    String(
                                        format: String(
                                            localized: "At %@: %lld → %lld dBm · dwell %lld s"),
                                        step.at.formatted(date: .omitted, time: .standard),
                                        step.rssiAtHandoff, step.rssiAfter, step.dwellSeconds)
                                )
                                .font(.caption2)
                                .foregroundColor(.secondary)
                            }
                            Spacer()
                            if step.isWeakLanding {
                                Text("Weak landing")
                                    .font(.caption2.bold())
                                    .foregroundColor(AppPalette.danger)
                            }
                        }
                        .padding(.horizontal, DesignToken.Spacing.card)
                        .padding(.vertical, DesignToken.Spacing.tight)
                    }
                }

                if log.pauseCount > 0 {
                    Text(
                        String(
                            format: String(
                                localized:
                                    "%lld gaps over a minute: the walk paused, so they are not dropouts."
                            ), log.pauseCount)
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .padding(.horizontal, DesignToken.Spacing.card)
                }
                Spacer(minLength: DesignToken.Spacing.compact)
            }
        }
    }

    private var events: some View {
        ToolkitCard(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    SectionLabel("Monitor roam events")
                    Spacer()
                    Text("\(roamEvents.count)")
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.secondary)
                }
                .padding(.horizontal, DesignToken.Spacing.card)
                .padding(.top, DesignToken.Spacing.medium)
                .padding(.bottom, DesignToken.Spacing.tight)
                if roamEvents.isEmpty {
                    Text("No roam events recorded by the Wi-Fi Monitor yet.")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .padding(.horizontal, DesignToken.Spacing.card)
                        .padding(.bottom, DesignToken.Spacing.card)
                } else {
                    ForEach(Array(roamEvents.reversed())) { event in
                        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
                            Image(
                                systemName: event.kind == .roamingFailure
                                    ? "exclamationmark.triangle" : "arrow.triangle.2.circlepath"
                            )
                            .foregroundColor(event.kind == .roamingFailure ? AppPalette.danger : .secondary)
                            VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                                Text(event.detail).font(.caption2)
                                Text(event.at.formatted(date: .abbreviated, time: .standard))
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, DesignToken.Spacing.card)
                        .padding(.vertical, DesignToken.Spacing.tight)
                    }
                    .padding(.bottom, DesignToken.Spacing.compact)
                }
            }
        }
    }

    private func icon(for kind: RoamingVerdict.Kind) -> String {
        switch kind {
        case .sticky: return "pin.slash"
        case .bandSteering: return "arrow.left.arrow.right"
        case .weak: return "exclamationmark.triangle"
        }
    }

    private func quality(for rssi: Int) -> Int {
        max(0, min(100, (rssi + 100) * 2))
    }
}
