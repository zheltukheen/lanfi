import Accessibility
import Charts
import SwiftUI

/// G13 Scope A: achieved Mbps against RSSI, from this walk's own measured
/// points. The curve is drawn only when it has enough pairs and spread; a
/// refusal names what is still missing instead of drawing a shape.
struct SurveyThroughputCard: View {
    let samples: [SurveySample]
    let band: WiFiBand?

    private var curve: SurveyThroughputCurve {
        SurveyThroughputCurve.build(from: samples, band: band)
    }

    var body: some View {
        let curve = curve
        return ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.micro) {
                SectionLabel("Throughput vs RSSI")
                if curve.isUsable {
                    Chart(curve.buckets, id: \.rssi) { bucket in
                        LineMark(
                            x: .value("RSSI", bucket.rssi),
                            y: .value("Mbps", bucket.mbps)
                        )
                        .foregroundStyle(Color.accentColor)
                        PointMark(
                            x: .value("RSSI", bucket.rssi),
                            y: .value("Mbps", bucket.mbps)
                        )
                        .foregroundStyle(Color.accentColor)
                    }
                    .chartYAxis { AxisMarks(position: .leading) }
                    .accessibilityChartDescriptor(
                        SurveyThroughputDescriptor(curve: curve)
                    )
                    .accessibilityLabel("Throughput vs RSSI")
                    .accessibilityValue(
                        String(
                            format: String(
                                localized: "%lld points · %lld to %lld dBm · %lld dB spread"),
                            curve.pairCount, curve.rssiRange?.lowerBound ?? 0,
                            curve.rssiRange?.upperBound ?? 0, curve.spreadDb)
                    )
                    .frame(height: 90)
                    Text(
                        String(
                            format: String(
                                localized: "%lld points · %lld to %lld dBm · %lld dB spread"),
                            curve.pairCount, curve.rssiRange?.lowerBound ?? 0,
                            curve.rssiRange?.upperBound ?? 0, curve.spreadDb)
                    )
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(.secondary)
                    Text(
                        "Measured on this walk with one adapter and one network; LanFi predicts no rate outside the measured range."
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                } else {
                    Text(Self.refusalMessage(curve))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private static func refusalMessage(_ curve: SurveyThroughputCurve) -> String {
        switch curve.refusal {
        case .tooFewPairs(let have, let need):
            return String(
                format: String(
                    localized: "Needs at least %lld measured points (%lld so far)."),
                need, have)
        case .narrowSpread(let haveDb, let needDb):
            return String(
                format: String(
                    localized: "Needs at least %lld dB of signal spread (%lld dB so far)."),
                needDb, haveDb)
        case .noMeasurements, .none:
            return String(
                localized: "No measured throughput yet. Use Measure on a survey point.")
        }
    }
}

/// Every tool is one visible click: the toolbar only had three icon toggles and
/// a menu, and the pattern of which click did what was impossible to guess.
struct SurveyToolCard: View {
    let mode: SurveyToolMode
    let onSelect: (SurveyToolMode) -> Void

    var body: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.micro) {
                SectionLabel("Plan tool")
                LazyVGrid(
                    columns: [
                        GridItem(.flexible(), spacing: DesignToken.Spacing.micro),
                        GridItem(.flexible(), spacing: DesignToken.Spacing.micro),
                    ],
                    spacing: DesignToken.Spacing.micro
                ) {
                    ForEach(SurveyToolMode.allCases) { tool in
                        chip(tool)
                    }
                }
                Text(mode.hint)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func chip(_ tool: SurveyToolMode) -> some View {
        let selected = mode == tool
        return Button {
            onSelect(tool)
        } label: {
            HStack(spacing: DesignToken.Spacing.tight) {
                Image(systemName: tool.icon)
                    .font(.caption2)
                Text(tool.shortTitle)
                    .font(.caption2.weight(selected ? .semibold : .regular))
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, DesignToken.Spacing.small)
            .padding(.vertical, DesignToken.Spacing.tight)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundColor(selected ? Theme.Surface.onAccent : .primary)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.control)
                    .fill(selected ? Self.tint(for: tool) : Theme.Surface.controlFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: Theme.Radius.control)
                    .stroke(Theme.Surface.border, lineWidth: selected ? 0 : 1)
            )
        }
        .buttonStyle(.plain)
        .help(tool.hint)
        .accessibilityLabel(tool.title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private static func tint(for tool: SurveyToolMode) -> Color {
        switch tool.tone {
        case .accent: return .accentColor
        case .green: return AppPalette.ok
        case .orange: return AppPalette.warning
        case .purple: return AppPalette.info
        case .cyan: return AppPalette.info
        }
    }
}

/// The newest recorded points, with the same colour the plan draws for each.
struct SurveyPointsCard: View {
    let samples: [SurveySample]
    let heatLayer: SurveyHeatLayer
    /// Judged against the same requirement as the plan's issue layer.
    var requirement: SurveyRequirement?
    let isMeasuring: Bool
    let onMeasure: () -> Void
    let onUndo: () -> Void
    let onRemove: (UUID) -> Void
    let onClear: () -> Void

    var body: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.micro) {
                HStack {
                    SectionLabel("Points")
                    Spacer()
                    Button(isMeasuring ? "Measuring…" : "Measure", action: onMeasure)
                        .buttonStyle(.borderless)
                        .font(.caption2)
                        .disabled(samples.isEmpty || isMeasuring)
                        .help("Run a speed test at the newest point")
                    Button("Undo", action: onUndo)
                        .buttonStyle(.borderless)
                        .font(.caption2)
                        .disabled(samples.isEmpty)
                }
                if samples.isEmpty {
                    Text("Click the plan to add the first point.")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                } else {
                    ForEach(Array(samples.suffix(14).reversed())) { sample in
                        row(sample)
                    }
                }
                Divider()
                Button(role: .destructive, action: onClear) {
                    Label("Clear all points", systemImage: "trash")
                        .font(.caption2)
                }
                .buttonStyle(.borderless)
                .disabled(samples.isEmpty)
            }
        }
    }

    private func row(_ sample: SurveySample) -> some View {
        HStack(spacing: DesignToken.Spacing.micro) {
            Circle()
                .fill(
                    SurveyHeatLayer.measuredValue(
                        sample, layer: heatLayer, requirement: requirement
                    ).map { surveyHeatColor($0, layer: heatLayer) }
                        ?? Color.secondary.opacity(0.4)
                )
                .frame(width: DesignToken.Layout.statusDot, height: DesignToken.Layout.statusDot)
            Text("\(sample.rssi) dBm")
                .font(.caption2.monospacedDigit())
                .frame(width: 52, alignment: .leading)
            Text(sample.ssid)
                .font(.caption2)
                .lineLimit(1)
            if sample.downloadMbps != nil || sample.uploadMbps != nil
                || sample.latencyMilliseconds != nil
            {
                Text(Self.measurementLabel(sample))
                    .font(.caption2.monospacedDigit())
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            Button {
                onRemove(sample.id)
            } label: {
                Image(systemName: "xmark")
                    .font(DesignToken.Typography.annotation)
            }
            .buttonStyle(.borderless)
            .help("Remove point")
            .accessibilityLabel("Remove survey point")
        }
    }

    private static func measurementLabel(_ sample: SurveySample) -> String {
        var parts = [ToolkitFormat.megabitsPerSecond(sample.downloadMbps)]
        if sample.uploadMbps != nil {
            parts.append("↑ " + ToolkitFormat.megabitsPerSecond(sample.uploadMbps))
        }
        parts.append(ToolkitFormat.milliseconds(sample.latencyMilliseconds))
        return parts.joined(separator: " · ")
    }
}

/// VoiceOver audio graph for the throughput-versus-RSSI curve: one continuous
/// series, one point per bucket. The pitch climbs with the signal level.
private struct SurveyThroughputDescriptor: AXChartDescriptorRepresentable {
    let curve: SurveyThroughputCurve

    func makeChartDescriptor() -> AXChartDescriptor {
        let points = curve.accessibilityPoints
        let peak = points.map(\.mbps).max() ?? 1
        let yAxis = AXNumericDataAxisDescriptor(
            title: "Mbps",
            range: 0...max(peak, 1),
            gridlinePositions: []
        ) { value in String(format: "%.0f Mbps", value) }
        let low = points.first?.rssi ?? -90
        let high = points.last?.rssi ?? -30
        let xAxis = AXNumericDataAxisDescriptor(
            title: "RSSI",
            range: low...max(high, low + 1),
            gridlinePositions: []
        ) { value in "\(Int(value.rounded())) dBm" }
        let title = String(localized: "Throughput vs RSSI")
        return AXChartDescriptor(
            title: title,
            summary: String(
                format: String(
                    localized: "%lld points · %lld to %lld dBm · %lld dB spread"),
                curve.pairCount, curve.rssiRange?.lowerBound ?? 0,
                curve.rssiRange?.upperBound ?? 0, curve.spreadDb),
            xAxis: xAxis,
            yAxis: yAxis,
            additionalAxes: [],
            series: [
                AXDataSeriesDescriptor(
                    name: title,
                    isContinuous: true,
                    dataPoints: points.map { point in
                        AXDataPoint(
                            x: point.rssi,
                            y: point.mbps,
                            label: String(
                                format: "%lld dBm, %.1f Mbps",
                                Int(point.rssi.rounded()), point.mbps))
                    })
            ])
    }
}
