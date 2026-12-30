//
//  SignalHistoryView.swift
//

import LanFiCore
import SwiftUI
import Charts
import Accessibility

struct SignalHistoryView: View {
    @ObservedObject var viewModel: AnalyzerViewModel

    // Состояние для интерактивности
    @State private var hoverLocation: CGPoint? = nil
    @State private var hoverIndex: Int? = nil
    @State private var zoom = 1.0
    @AppStorage(AppSettingsKey.historyChartMode.rawValue) private var chartModeRaw = HistoryChartMode.signal.rawValue
    @Environment(\.openWindow) private var openWindow
    var isFullScreen = false

    private var chartMode: HistoryChartMode {
        HistoryChartMode(rawValue: chartModeRaw) ?? .signal
    }

    // Константы масштаба
    private let minDbm: Double = -100
    private let maxDbm: Double = 0

    var body: some View {
        let isPercent = viewModel.signalDisplayMode == .percent
        // Noise has no percent representation, so percent mode stays signal-only.
        let mode = effectiveMode

        // 1. Вычисляем пределы по оси X
        let chartNetworks = viewModel.chartNetworks
        let maxDataPoints = max(
            1,
            chartNetworks.compactMap { viewModel.signalHistory[$0.id]?.count }.max() ?? 1
        )
        // Добавляем 15% справа для подписей
        let xDomainMax = max(1, Int(Double(maxDataPoints) * 1.15))
        let visibleSpan = max(2, Int(Double(xDomainMax) / max(zoom, 1)))
        let xDomainMin = max(0, xDomainMax - visibleSpan)

        let signalObserved = chartNetworks.flatMap { viewModel.signalHistory[$0.id] ?? [] }
        let noiseObserved =
            mode.showsNoise
            ? chartNetworks.flatMap { (viewModel.noiseHistory[$0.id] ?? []).compactMap { $0 } }
            : []
        let observed = (mode.showsSignal ? signalObserved : []) + noiseObserved
        let observedMin = observed.min() ?? Int(minDbm)
        let observedMax = observed.max() ?? Int(maxDbm)
        let span = max(12, observedMax - observedMin)
        let padding = max(4, Int(Double(span) * 0.12))
        let minDomain =
            isPercent
            ? 0.0
            : max(-100.0, min(Double(observedMin - padding), -40))
        let maxDomain =
            isPercent
            ? 100.0
            : min(0.0, max(Double(observedMax + padding), minDomain + 20))

        Chart {
            // ---------------------------
            // 1. ГРАФИКИ СЕТЕЙ
            // ---------------------------
            ForEach(chartNetworks) { network in
                if let history = viewModel.signalHistory[network.id], !history.isEmpty {

                    let isSelected = (viewModel.selectedNetworkId == network.id)
                    let color = viewModel.colorFor(networkId: network.id)

                    // Рисуем линию и заливку
                    if mode.showsSignal {
                        ForEach(Array(history.enumerated()), id: \.offset) { index, signal in
                            SignalTrace(
                                x: .value("Time", index),
                                y: .value("Signal", isPercent ? viewModel.convertToPercent(signal) : Double(signal)),
                                yBase: .value("Base", minDomain),
                                traceID: network.id,  // ID сети для правильного цвета линий
                                color: color,
                                isSelected: isSelected,
                                interpolation: .stepEnd
                            )
                        }

                    }
                    // Noise floor for the same samples: dashed and dimmed so it
                    // never competes with the signal trace.
                    if mode.showsNoise,
                        let noise = viewModel.noiseHistory[network.id], !noise.isEmpty
                    {
                        ForEach(Array(noise.enumerated()), id: \.offset) { index, value in
                            if let value {
                                LineMark(
                                    x: .value("Time", index),
                                    y: .value("Noise", Double(value)),
                                    series: .value("ID", "noise-\(network.id)")
                                )
                                .foregroundStyle(
                                    ChartStyle.noiseColor.opacity(isSelected ? 1 : ChartStyle.noiseOpacity)
                                )
                                .lineStyle(ChartStyle.noiseStroke)
                                .interpolationMethod(.stepEnd)
                            }
                        }
                    }

                    // Labels at nearby levels overlap, especially on the noise floor.
                    if isSelected, let lastValue = values(for: network.id, at: history.count - 1).first {
                        PointMark(
                            x: .value("RightEdge", xDomainMax),
                            y: .value("Value", isPercent ? viewModel.convertToPercent(lastValue) : Double(lastValue))
                        )
                        .symbolSize(0)
                        .annotation(position: .leading, alignment: .leading, spacing: DesignToken.Spacing.tight) {
                            Text(network.displayName)
                                .font(.caption2)
                                .fontWeight(.bold)
                                .foregroundColor(mode == .noise ? ChartStyle.noiseColor : color)
                                .lineLimit(1)
                                .fixedSize()
                        }
                    }
                }
            }

            // ---------------------------
            // 2. КУРСОР И ТУЛТИПЫ
            // ---------------------------
            cursorOverlay(isPercent: isPercent, maxDataPoints: maxDataPoints)
        }
        // Настройки осей
        .chartYScale(domain: minDomain...maxDomain)
        .chartXScale(domain: xDomainMin...xDomainMax)
        .chartXAxis(.hidden)
        .chartPlotStyle { plot in
            plot
                .padding(.top, DesignToken.Spacing.medium)
                .padding(.bottom, DesignToken.Spacing.tight)
        }
        .chartYAxis {
            if isPercent {
                AxisMarks(position: .leading, values: [0, 25, 50, 75, 100]) { value in
                    AxisGridLine(stroke: ChartStyle.gridStroke).foregroundStyle(ChartStyle.gridColor)
                    AxisValueLabel {
                        if let intValue = value.as(Int.self) {
                            Text("\(intValue)%")
                                .font(ChartStyle.axisLabelFont)
                                .foregroundColor(ChartStyle.axisLabelColor)
                        }
                    }
                }
            } else {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 6)) { value in
                    AxisGridLine(stroke: ChartStyle.gridStroke).foregroundStyle(ChartStyle.gridColor)
                    AxisValueLabel {
                        if let doubleValue = value.as(Double.self) {
                            Text("\(Int(doubleValue)) dBm")
                                .font(ChartStyle.axisLabelFont)
                                .foregroundColor(ChartStyle.axisLabelColor)
                        }
                    }
                }
            }
        }
        // СЛОЙ ВЗАИМОДЕЙСТВИЯ
        .chartOverlay { proxy in
            GeometryReader { geo in
                let frame = geo[proxy.plotAreaFrame]

                Rectangle()
                    .fill(Color.clear)
                    .contentShape(Rectangle())
                    .frame(width: frame.width, height: frame.height)
                    .position(x: frame.midX, y: frame.midY)
                    .onContinuousHover { phase in
                        switch phase {
                        case .active(let location):
                            updateCursor(at: location, proxy: proxy, maxDataPoints: maxDataPoints)
                        case .ended:
                            self.hoverLocation = nil
                            self.hoverIndex = nil
                        }
                    }
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                updateCursor(at: value.location, proxy: proxy, maxDataPoints: maxDataPoints)
                            }
                            .onEnded { value in
                                handleClick(at: value.location, proxy: proxy, maxDataPoints: maxDataPoints)
                            }
                    )
            }
        }
        .padding(.top, DesignToken.Spacing.large)
        .padding(.bottom, DesignToken.Spacing.compact)
        .padding(.leading, DesignToken.Spacing.medium)
        .padding(.trailing, DesignToken.Spacing.large)
        .overlay {
            if observed.isEmpty {
                AppEmptyState(icon: "clock.arrow.circlepath", title: Text("No samples yet"))
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.Surface.panel)
            }
        }
        .overlay(alignment: .topTrailing) {
            HStack(spacing: DesignToken.Spacing.micro) {
                Picker("History mode", selection: $chartModeRaw) {
                    ForEach(HistoryChartMode.allCases) { item in
                        Text(item.title).tag(item.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .frame(width: 148)
                .disabled(isPercent)
                .help(
                    isPercent
                        ? "Noise is only available in dBm mode"
                        : "Show signal, noise or both")
                if mode == .both {
                    Text("solid signal · dashed noise")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                Button {
                    zoom = min(8, zoom * 1.5)
                } label: {
                    Image(systemName: "plus.magnifyingglass")
                }
                .buttonStyle(.borderless).disabled(zoom >= 8)
                .help("Zoom in")
                .accessibilityLabel("Zoom in")
                Button {
                    zoom = max(0.5, zoom / 1.5)
                } label: {
                    Image(systemName: "minus.magnifyingglass")
                }
                .buttonStyle(.borderless).disabled(zoom <= 0.5)
                .help("Zoom out")
                .accessibilityLabel("Zoom out")
                if isFullScreen {
                    Button {
                        NSApp.keyWindow?.toggleFullScreen(nil)
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                    }
                    .buttonStyle(.borderless)
                    .help("Leave full screen")
                    .accessibilityLabel("Leave full screen")
                } else {
                    Button {
                        openWindow(id: "history")
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                    }
                    .buttonStyle(.borderless)
                    .help("Open history in a window")
                    .accessibilityLabel("Open history in a window")
                }
                HistoryExportMenu(viewModel: viewModel)
            }
            .padding(DesignToken.Spacing.small)
        }
        .background(Theme.Surface.panel)
        .accessibilityElement(children: .ignore)
        .accessibilityChartDescriptor(
            SignalHistoryDescriptor(
                series: chartNetworks.flatMap { network -> [SignalSeries] in
                    guard let history = viewModel.signalHistory[network.id], !history.isEmpty
                    else { return [] }
                    var series: [SignalSeries] = []
                    if mode.showsSignal {
                        series.append(
                            SignalSeries(
                                name: network.displayName,
                                values: history.map {
                                    isPercent ? viewModel.convertToPercent($0) : Double($0)
                                }
                            ))
                    }
                    if mode.showsNoise, let noise = viewModel.noiseHistory[network.id] {
                        let values = noise.compactMap { $0 }.map(Double.init)
                        if !values.isEmpty {
                            series.append(
                                SignalSeries(name: "\(network.displayName) noise", values: values))
                        }
                    }
                    return series
                },
                isPercent: isPercent,
                maxPoints: maxDataPoints,
                minDomain: minDomain,
                maxDomain: maxDomain
            )
        )
        .onAppear {
            guard isFullScreen else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                NSApp.keyWindow?.toggleFullScreen(nil)
            }
        }
        .accessibilityLabel("Signal history for \(chartNetworks.count) networks")
        .accessibilityValue(
            viewModel.selectedNetworkId.flatMap { id in
                guard let count = viewModel.signalHistory[id]?.count else { return nil }
                return values(for: id, at: count - 1).first.map {
                    let value = isPercent ? "\(Int(viewModel.convertToPercent($0)))%" : "\($0) dBm"
                    return "\(viewModel.networks.first { $0.id == id }?.displaySSID ?? "selected network"): \(value)"
                }
            } ?? "No network selected"
        )
    }

    // MARK: - Subviews & Builders

    @ChartContentBuilder
    private func cursorOverlay(isPercent: Bool, maxDataPoints: Int) -> some ChartContent {
        if let idx = hoverIndex {
            RuleMark(x: .value("Cursor", idx))
                .foregroundStyle(ChartStyle.cursorColor)
                .lineStyle(ChartStyle.cursorStroke)
                .annotation(position: .top, alignment: .center) {
                    let secondsAgo = Int((Double(maxDataPoints - 1 - idx) * viewModel.refreshInterval).rounded())
                    Text(formatTimeAgo(seconds: secondsAgo))
                        .font(ChartStyle.axisLabelFont)
                        .foregroundColor(.primary)
                        .chartTooltipSurface()
                }

            if let selectedId = viewModel.selectedNetworkId,
                let value = values(for: selectedId, at: idx).first
            {
                let val = isPercent ? viewModel.convertToPercent(value) : Double(value)
                let color = effectiveMode == .noise ? ChartStyle.noiseColor : viewModel.colorFor(networkId: selectedId)
                let noise = effectiveMode == .both ? noiseSample(for: selectedId, at: idx) : nil

                PointMark(
                    x: .value("Cursor", idx),
                    y: .value("Value", val)
                )
                .symbol {
                    Circle()
                        .fill(color)
                        .frame(width: DesignToken.Layout.statusDot, height: DesignToken.Layout.statusDot)
                        .overlay(Circle().stroke(.white, lineWidth: Theme.Stroke.hairline))
                }
                .annotation(position: .topLeading, spacing: 0) {
                    VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                        Text(isPercent ? "\(Int(val))%" : "\(value) dBm")
                            .font(ChartStyle.axisLabelFont.bold())
                            .foregroundStyle(color)
                        if let noise {
                            Text("\(noise) dBm noise")
                                .font(ChartStyle.axisLabelFont)
                                .foregroundStyle(ChartStyle.noiseColor)
                        }
                    }
                    .chartTooltipSurface(tint: color)
                    .offset(x: -10, y: -10)
                }
            }
        }
    }

    // MARK: - Interaction Logic

    private var effectiveMode: HistoryChartMode {
        viewModel.signalDisplayMode == .percent ? .signal : chartMode
    }

    private func noiseSample(for id: String, at index: Int) -> Int? {
        guard let samples = viewModel.noiseHistory[id], samples.indices.contains(index) else { return nil }
        return samples[index]
    }

    private func values(for id: String, at index: Int) -> [Int] {
        guard let signal = viewModel.signalHistory[id], signal.indices.contains(index) else { return [] }
        return effectiveMode.visibleValues(signal: signal[index], noise: noiseSample(for: id, at: index))
    }

    private func updateCursor(at location: CGPoint, proxy: ChartProxy, maxDataPoints: Int) {
        guard let index = proxy.value(atX: location.x, as: Int.self) else { return }
        let clamped = max(0, min(maxDataPoints - 1, index))
        self.hoverLocation = location
        self.hoverIndex = clamped
    }

    private func handleClick(at location: CGPoint, proxy: ChartProxy, maxDataPoints: Int) {
        guard let index = proxy.value(atX: location.x, as: Int.self) else { return }
        let clamped = max(0, min(maxDataPoints - 1, index))
        self.hoverLocation = location
        self.hoverIndex = clamped

        guard let cursorYValue = proxy.value(atY: location.y, as: Double.self) else { return }

        let isPercent = viewModel.signalDisplayMode == .percent
        var bestMatch: String? = nil
        var minDiff: Double = Double.greatestFiniteMagnitude
        let tolerance = isPercent ? 20.0 : 15.0  // Зона чувствительности клика

        for network in viewModel.chartNetworks {
            for value in values(for: network.id, at: clamped) {
                let plotValue = isPercent ? viewModel.convertToPercent(value) : Double(value)
                let diff = abs(cursorYValue - plotValue)

                // Если кликнули близко к линии
                if diff < minDiff && diff < tolerance {
                    minDiff = diff
                    bestMatch = network.id
                }
            }
        }

        // ИЗМЕНЕНИЕ: Просто присваиваем bestMatch.
        // Если bestMatch == nil (клик в пустоту), то выделение сбросится.
        viewModel.selectedNetworkId = bestMatch
    }

    private func formatTimeAgo(seconds: Int) -> String {
        if seconds < 0 { return "Future" }
        if seconds < 5 { return "Now" }
        let date = Date().addingTimeInterval(TimeInterval(-seconds))
        return TimeFormat.clock.string(from: date)
    }
}

// MARK: - Helper Component
struct SignalTrace<X: Plottable, Y: Plottable>: ChartContent {
    let x: PlottableValue<X>
    let y: PlottableValue<Y>
    let yBase: PlottableValue<Y>
    let traceID: String
    let color: Color
    let isSelected: Bool
    let interpolation: InterpolationMethod

    var body: some ChartContent {
        if isSelected {
            AreaMark(
                x: x,
                yStart: yBase,
                yEnd: y,
                series: .value("ID", traceID)
            )
            .interpolationMethod(interpolation)
            .foregroundStyle(color.opacity(0.4))
        }

        LineMark(
            x: x,
            y: y,
            series: .value("ID", traceID)
        )
        .interpolationMethod(interpolation)
        .foregroundStyle(color)
        .lineStyle(StrokeStyle(lineWidth: isSelected ? 3 : 1.5))
        .opacity(isSelected ? 1.0 : 0.5)
    }
}

private struct SignalSeries {
    let name: String
    let values: [Double]
}

private struct SignalHistoryDescriptor: AXChartDescriptorRepresentable {
    let series: [SignalSeries]
    let isPercent: Bool
    let maxPoints: Int
    let minDomain: Double
    let maxDomain: Double

    func makeChartDescriptor() -> AXChartDescriptor {
        let xAxis = AXNumericDataAxisDescriptor(
            title: "Time",
            range: 0...Double(max(1, maxPoints)),
            gridlinePositions: []
        ) { value in "Sample \(Int(value))" }
        let yAxis = AXNumericDataAxisDescriptor(
            title: isPercent ? "Signal quality" : "RSSI",
            range: minDomain...maxDomain,
            gridlinePositions: []
        ) { value in
            isPercent ? "\(Int(value)) percent" : "\(Int(value)) dBm"
        }
        let dataSeries = series.map { item in
            AXDataSeriesDescriptor(
                name: item.name,
                isContinuous: true,
                dataPoints: item.values.enumerated().map { index, value in
                    AXDataPoint(x: Double(index), y: value, label: "\(item.name), sample \(index)")
                }
            )
        }
        return AXChartDescriptor(
            title: "Signal history",
            summary: series.isEmpty
                ? "No signal history"
                : "\(series.count) networks, \(series.map(\.values.count).max() ?? 0) samples",
            xAxis: xAxis,
            yAxis: yAxis,
            additionalAxes: [],
            series: dataSeries
        )
    }
}
