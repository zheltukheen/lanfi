import Charts
import SwiftUI

struct HistoryInspectorSection: View {
    let network: NetworkModel
    @ObservedObject var viewModel: AnalyzerViewModel

    private struct Point: Identifiable {
        let id: Int
        let value: Int
        let series: String
    }

    private var points: [Point] {
        let signal = viewModel.signalHistory[network.id] ?? []
        let noise = viewModel.noiseHistory[network.id] ?? []
        let snr = viewModel.snrHistory[network.id] ?? []
        var result: [Point] = []
        for (index, value) in signal.enumerated() {
            result.append(Point(id: index * 3, value: value, series: "Signal"))
        }
        for (index, value) in noise.enumerated() {
            if let value { result.append(Point(id: index * 3 + 1, value: value, series: "Noise")) }
        }
        for (index, value) in snr.enumerated() {
            if let value { result.append(Point(id: index * 3 + 2, value: value, series: "SNR")) }
        }
        return result
    }

    private var statistics: HistoryStatistics? {
        viewModel.history.signalStatistics(for: network.id)
    }

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.micro) {
                if points.isEmpty {
                    Text("Collecting samples…")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 80)
                } else {
                    Chart(points) { point in
                        LineMark(
                            x: .value("Sample", point.id / 3),
                            y: .value("dB", point.value)
                        )
                        .foregroundStyle(by: .value("Metric", point.series))
                        .interpolationMethod(.stepEnd)
                    }
                    .chartYScale(domain: -105...5)
                    .chartXAxis(.hidden)
                    .frame(height: 120)
                    .accessibilityLabel("Signal, noise and SNR history")
                    .accessibilityValue(
                        points.suffix(6).map { "\($0.series) \($0.value) dB" }.joined(separator: ", ")
                    )
                }

                if let statistics {
                    Text(
                        "Min \(statistics.minimum) · Avg \(statistics.averageRounded) · Max \(statistics.maximum) · p95 \(statistics.p95) dBm"
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                }
            }
            .padding(DesignToken.Spacing.tight)
        } label: {
            Label("Signal / noise / SNR", systemImage: "chart.xyaxis.line")
        }
    }
}

struct UtilizationInspectorSection: View {
    let network: NetworkModel
    @ObservedObject var viewModel: AnalyzerViewModel

    private var values: [Int] {
        (viewModel.utilizationHistory[network.id] ?? []).compactMap { $0 }
    }

    private var statistics: HistoryStatistics? {
        viewModel.history.utilizationStatistics(for: network.id)
    }

    var body: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.micro) {
                if values.isEmpty {
                    Text("AP does not advertise channel utilization (BSS Load).")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 70)
                } else {
                    Chart(Array(values.enumerated()), id: \.offset) { item in
                        AreaMark(
                            x: .value("Sample", item.offset),
                            y: .value("Utilization %", item.element)
                        )
                        .foregroundStyle(AppPalette.warning.opacity(0.25))
                        LineMark(
                            x: .value("Sample", item.offset),
                            y: .value("Utilization %", item.element)
                        )
                        .foregroundStyle(AppPalette.warning)
                    }
                    .chartYScale(domain: 0...100)
                    .chartXAxis(.hidden)
                    .frame(height: 100)
                    .accessibilityLabel("Channel utilization history")
                    .accessibilityValue("Latest \(values.last ?? 0) percent, maximum \(values.max() ?? 0) percent")
                }

                if let statistics {
                    Text(
                        "Min \(statistics.minimum)% · Avg \(statistics.averageRounded)% · Max \(statistics.maximum)% · p95 \(statistics.p95)%"
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                }
            }
            .padding(DesignToken.Spacing.tight)
        } label: {
            HStack {
                Label("Channel utilization", systemImage: "gauge.with.dots.needle.67percent")
                Spacer()
                if let last = values.last {
                    Text("\(last)%").font(.caption2).foregroundColor(.secondary)
                }
            }
        }
    }
}
