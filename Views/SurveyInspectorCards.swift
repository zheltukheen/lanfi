import SwiftUI

/// Plan name, floor and the survey's own status line.
struct SurveyHeaderCard: View {
    let project: SurveyProject
    let statusMessage: String

    var body: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                HStack {
                    Image(systemName: "map")
                        .foregroundColor(.accentColor)
                    Text(project.name)
                        .font(Theme.Typography.cardTitle)
                        .lineLimit(1)
                    Spacer()
                }
                Text(
                    String(
                        format: String(localized: "Floor %lld · %lld points"),
                        project.floorLevel + 1, project.samples.count)
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                Text(statusMessage)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// Coverage numbers for the walk. Averages and best values are computed by the
/// caller from the same samples the heatmap draws, so this card cannot show a
/// different set of points than the plan.
struct SurveyMetricsCard: View {
    let samples: [SurveySample]
    let walls: Int
    let rooms: Int
    let accessPoints: Int
    let calibrationText: String?

    private var average: Int? {
        samples.isEmpty ? nil : samples.map(\.rssi).reduce(0, +) / samples.count
    }

    private var best: Int? { samples.map(\.rssi).max() }

    var body: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                SectionLabel("Coverage")
                HStack(spacing: DesignToken.Spacing.medium) {
                    ToolkitMetric(title: "Points", value: "\(samples.count)")
                    ToolkitMetric(
                        title: "Average",
                        value: average.map { "\($0) dBm" } ?? "—",
                        tint: average.map { $0 >= -65 ? AppPalette.ok : AppPalette.warning } ?? .primary)
                    ToolkitMetric(
                        title: "Best", value: best.map { "\($0) dBm" } ?? "—",
                        tint: best.map { $0 >= -55 ? AppPalette.ok : .primary } ?? .primary)
                }
                HStack(spacing: DesignToken.Spacing.medium) {
                    ToolkitMetric(title: "Walls", value: "\(walls)")
                    ToolkitMetric(title: "Rooms", value: "\(rooms)")
                    ToolkitMetric(title: "APs", value: "\(accessPoints)")
                }
                if let calibrationText {
                    Text(calibrationText)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        }
    }
}

/// The static "how to survey" card. It carries no state, so the four steps
/// cannot drift between plan modes.
struct SurveyTipsCard: View {
    var body: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.micro) {
                SectionLabel("How to survey")
                tipRow("1", "Import a floor plan or create a blank metre grid.")
                tipRow("2", "Walk the area and click to record RSSI.")
                tipRow("3", "Add walls and rooms for realistic attenuation.")
                tipRow("4", "Export a PDF report or inspect the 3D view.")
            }
        }
    }

    private func tipRow(_ number: String, _ text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: DesignToken.Spacing.micro) {
            Text(number)
                .font(Theme.Typography.badge)
                .frame(width: 15, height: 15)
                .background(DesignToken.Surface.selectionFill, in: Circle())
            Text(text)
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
