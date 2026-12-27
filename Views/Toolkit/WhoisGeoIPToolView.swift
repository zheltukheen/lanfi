import SwiftUI

/// One screen for Whois and GeoIP: one target field, both answers on one page.
/// Each answer keeps its own state, source and checked time, and My IP is an
/// explicit mode that never replaces the target field's mode by accident.
struct WhoisGeoIPToolView: View {
    @ObservedObject var whois: WhoisToolModel
    @ObservedObject var geo: GeoIPToolModel
    /// True when the screen was opened through the GeoIP alias. A stored My IP
    /// result is hidden and no lookup runs automatically.
    var opensFromGeoIPAlias = false

    private var presentation: WhoisGeoIPPresentation {
        WhoisGeoIPPresentation(
            mode: geo.lastWasMyIP ? .myIP : .target,
            target: whois.query,
            whoisRunning: whois.isRunning,
            geoRunning: geo.isRunning,
            whoisReport: whois.report,
            geoReport: geo.report,
            whoisError: whois.errorMessage,
            geoError: geo.errorMessage,
            whoisResultTarget: whois.resultTarget,
            geoResultTarget: geo.resultTarget,
            geoResultWasMyIP: geo.lastWasMyIP,
            whoisCheckedAt: whois.checkedAt,
            geoCheckedAt: geo.checkedAt
        )
    }

    private var isRunning: Bool { presentation.isRunning }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
                targetCard
                if !presentation.hasContent, !presentation.isRunning {
                    ToolkitEmptyState(
                        icon: "doc.text.magnifyingglass",
                        title: "Look up a domain",
                        message:
                            "Enter a domain or IP address to check registration and location. Choose My IP to check your public address."
                    )
                } else if presentation.mode == .myIP {
                    subresultHeader(
                        title: "GeoIP", state: presentation.geoState,
                        source: geo.resultSource, checkedAt: presentation.geoCheckedAt)
                    GeoIPToolView(model: geo, showsControls: false)
                } else {
                    subresultHeader(
                        title: "Whois", state: presentation.whoisState,
                        source: whois.resultSource, checkedAt: presentation.whoisCheckedAt)
                    WhoisToolView(model: whois, showsControls: false)
                    Divider()
                    subresultHeader(
                        title: "GeoIP", state: presentation.geoState,
                        source: geo.resultSource, checkedAt: presentation.geoCheckedAt)
                    GeoIPToolView(model: geo, showsControls: false)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .appContentPadding()
        }
        .onAppear {
            if opensFromGeoIPAlias { geo.discardMyIPResultIfNeeded() }
        }
        .onChange(of: opensFromGeoIPAlias) { value in
            if value { geo.discardMyIPResultIfNeeded() }
        }
    }

    private var targetCard: some View {
        ToolkitCard {
            HStack(spacing: DesignToken.Spacing.small) {
                ToolTargetField(
                    text: $whois.query, placeholder: "Domain, host or IP address",
                    isRunning: isRunning, onSubmit: runBoth
                )
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: DesignToken.Layout.controlWidthLarge)
                .disabled(isRunning)
                AppButton("Look Up", tone: .primary) { runBoth() }
                    .disabled(isRunning || target.isEmpty)
                AppButton("My IP", systemImage: "location") {
                    whois.clear()
                    geo.query = ""
                    geo.run(myIP: true)
                }
                .disabled(isRunning)
                AppButton("Clear", tone: .quiet) {
                    whois.clear()
                    geo.clear()
                }
                .disabled(isRunning || !presentation.hasContent)
                Spacer()
                StatusPill(text: presentation.statusText, tone: statusTone)
            }
        }
    }

    private func subresultHeader(
        title: LocalizedStringKey, state: WhoisGeoIPSubstate, source: String, checkedAt: Date?
    ) -> some View {
        HStack(spacing: DesignToken.Spacing.small) {
            SectionLabel(title)
            Text(state.label)
                .font(.caption2)
                .foregroundColor(.secondary)
            Spacer()
            Text(verbatim: "Source: \(source)")
                .font(.caption2.monospaced())
                .foregroundColor(.secondary)
            if let checkedAt {
                Text(
                    verbatim:
                        "Checked: \(checkedAt.formatted(date: .abbreviated, time: .shortened))"
                )
                .font(.caption2)
                .foregroundColor(.secondary)
            }
        }
    }

    private var target: String { whois.query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var statusTone: StatusTone {
        switch presentation.statusTone {
        case .neutral: return .neutral
        case .running: return .running
        case .good: return .good
        case .warning: return .warning
        case .bad: return .bad
        }
    }

    private func runBoth() {
        guard !isRunning, !target.isEmpty else { return }
        geo.query = target
        whois.run()
        geo.run()
    }
}
