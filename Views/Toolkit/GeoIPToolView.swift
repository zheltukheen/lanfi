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
                header(report)
                HStack(alignment: .top, spacing: DesignToken.Spacing.medium) {
                    locationCard(report)
                    networkCard(report)
                }
                coordinatesCard(report)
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
                    onSubmit: { model.run() }
                )
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 280)
                .onSubmit { model.run() }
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

    private func header(_ report: GeoIPReport) -> some View {
        ToolkitCard {
            HStack(spacing: DesignToken.Spacing.medium) {
                Text(report.flagEmoji)
                    .font(Theme.Typography.verdictGlyph)
                VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                    Text(report.locationLine.isEmpty ? report.ip : report.locationLine)
                        .font(.title3.bold())
                    Text("\(report.ip) · \(report.type)")
                        .font(.caption.monospaced())
                        .foregroundColor(.secondary)
                }
                Spacer()
                if report.query == "My IP" {
                    StatusPill(text: "This Mac", tone: .good)
                }
            }
        }
    }

    private func locationCard(_ report: GeoIPReport) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                SectionLabel("Location")
                detail("City", report.city)
                detail("Region", report.region)
                detail("Country", "\(report.country) (\(report.countryCode))")
                detail("Continent", report.continent)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func networkCard(_ report: GeoIPReport) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                SectionLabel("Network")
                detail("ASN", report.asn.map { "AS\($0)" } ?? "—")
                detail("Organization", report.organization)
                detail("ISP", report.isp)
                detail("Timezone", "\(report.timezone) \(report.utcOffset)")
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

    private func detail(_ title: LocalizedStringKey, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
                .frame(width: 92, alignment: .leading)
            Text(value.isEmpty ? "—" : value)
                .font(.caption)
                .textSelection(.enabled)
            Spacer()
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
        let text = """
            LanFi GeoIP \(report.query)
            IP: \(report.ip)
            Location: \(report.locationLine)
            Country: \(report.country) (\(report.countryCode))
            ASN: \(report.asn.map { "AS\($0)" } ?? "—")
            Organization: \(report.organization)
            ISP: \(report.isp)
            Coordinates: \(report.coordinateText)
            Timezone: \(report.timezone) \(report.utcOffset)
            """
        Clipboard.copy(text)
    }
}
