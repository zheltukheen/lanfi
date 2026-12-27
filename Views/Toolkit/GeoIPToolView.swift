import AppKit
import SwiftUI
import LanFiCore

struct GeoIPToolView: View {
    @ObservedObject var model: GeoIPToolModel
    /// False when the merged Whois & GeoIP screen owns the query field and the
    /// scroll view.
    var showsControls = true

    var body: some View {
        Group {
            if showsControls {
                ScrollView {
                    VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
                        controls
                        results
                    }
                    .appContentPadding()
                }
            } else {
                results
            }
        }
    }

    @ViewBuilder
    private var results: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
            if let error = model.errorMessage {
                ToolkitErrorBanner(message: error)
            }
            if let report = model.report {
                resultHeader(report)
                HStack(alignment: .top, spacing: DesignToken.Spacing.medium) {
                    locationCard(report)
                    networkCard(report)
                }
                coordinatesCard(report)
                sourceCard
            } else if !model.isRunning, showsControls {
                ToolkitEmptyState(
                    icon: "globe",
                    title: "Locate an IP address",
                    message:
                        "Type an IP or hostname, or use My IP. Hostnames are resolved locally first; only the address is sent to ipwho.is."
                )
            }
        }
    }

    private var controls: some View {
        ToolkitCard {
            HStack(spacing: DesignToken.Spacing.compact) {
                ToolTargetField(
                    text: $model.query, placeholder: "IP address or hostname",
                    isRunning: model.isRunning, onSubmit: { model.run() }
                )
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 280)
                AppButton("Look Up", tone: .primary) { model.run() }
                    .disabled(model.isRunning)
                AppButton("My IP", systemImage: "location", isEnabled: !model.isRunning) {
                    model.run(myIP: true)
                }
                AppButton("Copy", tone: .secondary) { copy() }
                    .disabled(model.report == nil)
                AppButton("Clear", tone: .quiet) { model.clear() }
                    .disabled(model.report == nil)
                Spacer()
                StatusPill(text: statusText, tone: statusTone)
            }
        }
    }

    private var statusText: String {
        if model.isRunning { return String(localized: "Looking up…") }
        guard let report = model.report else { return String(localized: "Ready") }
        return report.countryCode.isEmpty ? report.ip : "\(report.countryCode) · \(report.ip)"
    }

    private var statusTone: StatusTone {
        if model.isRunning { return .running }
        return model.report == nil ? .neutral : .good
    }

    private func resultHeader(_ report: GeoIPReport) -> some View {
        ResultHeader(
            title: Text(verbatim: report.locationLine.isEmpty ? report.ip : report.locationLine),
            subtitle: Text(verbatim: "\(report.ip) · \(report.type)"),
            glyph: .emoji(report.flagEmoji),
            trailing: {
                HStack(spacing: DesignToken.Spacing.small) {
                    Button("Copy") { copy() }
                        .buttonStyle(.link)
                        .font(.caption)
                    if model.lastWasMyIP {
                        StatusPill(text: "This Mac", tone: .good)
                    }
                }
            }
        )
    }

    private func locationCard(_ report: GeoIPReport) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                SectionLabel("Location")
                InspectorRow("City", report.city)
                InspectorRow("Region", report.region)
                InspectorRow("Country", "\(report.country) (\(report.countryCode))")
                InspectorRow("Continent", report.continent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func networkCard(_ report: GeoIPReport) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                SectionLabel("Network")
                InspectorRow("ASN", report.asn.map { "AS\($0)" } ?? "—")
                InspectorRow("Organization", report.organization)
                InspectorRow("ISP", report.isp)
                InspectorRow("Timezone", "\(report.timezone) \(report.utcOffset)")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func coordinatesCard(_ report: GeoIPReport) -> some View {
        ToolkitCard {
            HStack {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                    SectionLabel("Coordinates")
                    Text(report.coordinateText)
                        .font(.callout.monospacedDigit())
                }
                Spacer()
                AppButton("Open in Maps", systemImage: "map") {
                    openInMaps(report)
                }
            }
        }
    }

    /// Country, provider/ASN and the approximate position come from one
    /// lookup; they carry the lookup source and its own checked time instead
    /// of the registration dates shown by Whois.
    private var sourceCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                LabeledContent("Source", value: model.resultSource)
                LabeledContent(
                    "Checked",
                    value: model.checkedAt?.formatted(date: .abbreviated, time: .shortened) ?? "—"
                )
                Text("Country, network and coordinates are approximate data reported by the source.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func openInMaps(_ report: GeoIPReport) {
        guard
            let url = URL(
                string:
                    "https://maps.apple.com/?ll=\(report.latitude),\(report.longitude)&q=\(report.ip)"
            )
        else { return }
        NSWorkspace.shared.open(url)
    }

    private func copy() {
        guard let report = model.report else { return }
        let document = WhoisGeoIPCopy.geoIP(
            report: report, source: model.resultSource, checkedAt: model.checkedAt)
        Clipboard.copy(document.text)
    }
}
