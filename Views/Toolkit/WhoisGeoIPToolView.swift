import SwiftUI

/// One screen for Whois and GeoIP: one target field, both answers on one page.
struct WhoisGeoIPToolView: View {
    @ObservedObject var whois: WhoisToolModel
    @ObservedObject var geo: GeoIPToolModel
    private var showsMyIP: Bool { hasGeoContent && geo.lastWasMyIP }
    private var isRunning: Bool { whois.isRunning || geo.isRunning }

    private var hasGeoContent: Bool {
        geo.isRunning || geo.report != nil || geo.errorMessage != nil
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
                targetCard
                if !hasContent {
                    ToolkitEmptyState(
                        icon: "doc.text.magnifyingglass",
                        title: "Look up a domain",
                        message:
                            "Enter a domain or IP address to check registration and location. Choose My IP to check your public address."
                    )
                } else if showsMyIP {
                    GeoIPToolView(model: geo, showsControls: false)
                } else {
                    WhoisToolView(model: whois, showsControls: false)
                    if hasGeoContent {
                        Divider()
                        GeoIPToolView(model: geo, showsControls: false)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .appContentPadding()
        }
    }

    private var hasContent: Bool {
        hasGeoContent || (!showsMyIP && (whois.report != nil || whois.errorMessage != nil || whois.isRunning))
    }

    private var targetCard: some View {
        ToolkitCard {
            HStack(spacing: DesignToken.Spacing.small) {
                ToolTargetField(
                    text: $whois.query, placeholder: "Domain, host or IP address",
                    isRunning: whois.isRunning || geo.isRunning, onSubmit: runBoth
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
                .disabled(isRunning || !hasContent)
                Spacer()
                StatusPill(text: statusText, tone: statusTone)
            }
        }
    }

    private var target: String { whois.query.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var statusText: String {
        if isRunning { return String(localized: "Looking up…") }
        if whois.report == nil && geo.report == nil && hasContent { return String(localized: "Failed") }
        let target =
            showsMyIP
            ? (geo.report?.ip ?? "")
            : (whois.report?.name ?? geo.report?.ip ?? "")
        return target.isEmpty ? String(localized: "Ready") : target
    }

    private var statusTone: StatusTone {
        if isRunning { return .running }
        if !hasContent { return .neutral }
        if whois.report == nil && geo.report == nil { return .bad }
        return whois.errorMessage == nil && geo.errorMessage == nil ? .good : .neutral
    }

    private func runBoth() {
        guard !isRunning, !target.isEmpty else { return }
        geo.query = target
        whois.run()
        geo.run()
    }
}
