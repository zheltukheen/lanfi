import AppKit
import SwiftUI
import LanFiCore

struct GeoIPToolView: View {
    @ObservedObject var model: GeoIPToolModel

    var body: some View {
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
            }
        }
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

    private var sourceCard: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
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
