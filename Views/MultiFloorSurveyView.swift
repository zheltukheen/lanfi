import Accessibility
import AppKit
import SwiftUI

struct MultiFloorSurveyView: View {
    @ObservedObject var survey: SurveyViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var tilt = 48.0
    @State private var spacing = 110.0
    @State private var showPrediction = true
    @State private var floorAttenuation = 12.0
    @State private var useCalibration = true

    private var floors: [SurveyProject] { survey.projects }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                    Text("Multi-floor 3D view").font(Theme.Typography.heading)
                    Text("\(floors.count) floors · click a floor to open it").font(.caption).foregroundColor(.secondary)
                }
                Spacer()
                Button("Close") { dismiss() }
            }
            .padding(DesignToken.Spacing.card)
            Divider()
            HStack(spacing: DesignToken.Layout.contentPadding) {
                Label("Tilt", systemImage: "rotate.3d")
                Slider(value: $tilt, in: 0...75).frame(width: 180)
                Label("Spacing", systemImage: "square.3.layers.3d")
                Slider(value: $spacing, in: 40...180).frame(width: DesignToken.Layout.controlWidthComfortable)
                Toggle("Coverage", isOn: $showPrediction)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                Toggle("Calibrate", isOn: $useCalibration)
                    .toggleStyle(.switch)
                    .controlSize(.small)
                Label("Floor loss", systemImage: "arrow.up.arrow.down")
                Slider(value: $floorAttenuation, in: 0...30, step: 1).frame(
                    width: DesignToken.Layout.controlWidthMedium)
                Text("\(Int(floorAttenuation)) dB")
                    .monospacedDigit()
                    .foregroundColor(.secondary)
            }
            .font(.caption)
            .padding(DesignToken.Spacing.compact)
            Divider()
            floorDiffStrip
            Divider()

            GeometryReader { geo in
                ZStack {
                    Theme.Surface.window
                    if floors.isEmpty {
                        Text("Add floors in Site Survey first.").foregroundColor(.secondary)
                    } else {
                        ForEach(Array(floors.enumerated()), id: \.element.id) { index, floor in
                            floorCard(floor, index: index, total: floors.count, size: geo.size)
                        }
                    }
                }
            }
        }
        .frame(minWidth: DesignToken.Layout.sheetWidthWide, minHeight: 620)
    }

    private var floorInputs: [SurveyFloorInput] {
        floors.map {
            SurveyFloorInput(
                floorLevel: $0.floorLevel,
                floorHeightMeters: $0.floorHeightMeters,
                walls: $0.walls,
                obstacles: $0.obstacles,
                accessPoints: $0.accessPoints,
                cutouts: $0.cutouts,
                slabAttenuationDb: $0.slabAttenuationDb
            )
        }
    }

    private var comparisons: [SurveyFloorComparison] {
        SurveyFloorComparator.compare(
            floors: floors, floorAttenuationDb: floorAttenuation)
    }

    private var floorDiffStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: DesignToken.Spacing.small) {
                ForEach(comparisons) { comparison in
                    HStack(spacing: DesignToken.Spacing.micro) {
                        Text(comparison.floorName)
                            .font(.caption.bold())
                            .lineLimit(1)
                        Text(
                            "M \(comparison.measuredAverage.map(String.init) ?? "—") · P \(comparison.predictedAverage.map(String.init) ?? "—")"
                        )
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.secondary)
                        if let delta = comparison.delta {
                            Text(String(format: "%+d dB", delta))
                                .font(.caption2.monospacedDigit())
                                .foregroundColor(abs(delta) > 6 ? AppPalette.warning : AppPalette.ok)
                        }
                    }
                    .padding(.horizontal, DesignToken.Spacing.small)
                    .padding(.vertical, DesignToken.Spacing.tight)
                    .appCardSurface(radius: Theme.Radius.badge)
                    .help("Measured vs predicted average RSSI")
                    .accessibilityElement(children: .combine)
                    .accessibilityChartDescriptor(
                        FloorDiffDescriptor(comparison: comparison)
                    )
                    .accessibilityLabel(
                        floorDiffLabel(comparison)
                    )
                }
            }
            .padding(.horizontal, DesignToken.Spacing.card)
            .padding(.vertical, DesignToken.Spacing.tight)
        }
    }

    private func floorDiffLabel(_ comparison: SurveyFloorComparison) -> String {
        let measured =
            comparison.measuredAverage.map {
                String(format: String(localized: "Measured %lld dBm"), $0)
            } ?? String(localized: "Measured none")
        let predicted =
            comparison.predictedAverage.map {
                String(format: String(localized: "Predicted %lld dBm"), $0)
            } ?? String(localized: "Predicted none")
        return "\(measured), \(predicted)"
    }

    private func calibrationOffset(for floor: SurveyProject) -> Double {
        guard useCalibration else { return 0 }
        return SurveyCalibrationCalculator.compute(project: floor)?.offsetDb ?? 0
    }

    private func predictionOverlay(for floor: SurveyProject) -> some View {
        Canvas { context, size in
            guard floorInputs.contains(where: { !$0.accessPoints.isEmpty }) else { return }
            let cell: CGFloat = 7
            var y: CGFloat = 0
            while y < size.height {
                var x: CGFloat = 0
                while x < size.width {
                    let nx = Double(x / max(size.width, 1))
                    let ny = Double(y / max(size.height, 1))
                    if let rssi = SurveyPredictor.estimate3D(
                        x: nx, y: ny, targetFloorLevel: floor.floorLevel,
                        floors: floorInputs, planWidthMeters: floor.planWidthMeters ?? 30,
                        floorAttenuationDb: floorAttenuation,
                        calibrationDb: calibrationOffset(for: floor)
                    ) {
                        let t = min(max(Double(rssi + 90) / 50.0, 0), 1)
                        let color = Color(red: 0.9 - t * 0.8, green: 0.2 + t * 0.7, blue: 0.15)
                        context.fill(
                            Path(CGRect(x: x, y: y, width: cell + 0.5, height: cell + 0.5)),
                            with: .color(color.opacity(0.45))
                        )
                    }
                    x += cell
                }
                y += cell
            }
        }
    }

    /// Per-floor slab material. The floor's own value wins over the “Floor
    /// loss” slider, which stays the default for floors nobody set. The menu
    /// picks a named material; a hand-typed loss clears the name.
    private func slabMenu(_ floor: SurveyProject) -> some View {
        Menu {
            Button(String(localized: "Use the default")) {
                survey.setSlabMaterial(nil, for: floor.id)
            }
            Divider()
            ForEach(SurveySlabMaterial.allCases) { material in
                Button {
                    survey.setSlabMaterial(material, for: floor.id)
                } label: {
                    Text("\(material.title) · \(Int(material.attenuationDb)) dB")
                }
            }
            Divider()
            Button(String(localized: "Custom…")) { customSlabLoss(for: floor) }
        } label: {
            Text(slabLabel(floor))
                .font(.caption2)
        }
        .appMenuStyle()
        .help(
            String(localized: "Loss through this floor's slab, used by the 3D coverage prediction")
        )
    }

    /// "Concrete · 15 dB", or the bare number for a custom loss, or the
    /// sheet's own default. A floor saved before materials existed still shows
    /// a name when its number matches a preset.
    private func slabLabel(_ floor: SurveyProject) -> String {
        if let material = floor.slabMaterial ?? SurveySlabMaterial.matching(floor.slabAttenuationDb) {
            return "\(material.title) · \(Int(material.attenuationDb)) dB"
        }
        if let value = floor.slabAttenuationDb {
            return String(format: String(localized: "slab %@ dB"), String(format: "%.0f", value))
        }
        return String(localized: "slab default")
    }

    private func customSlabLoss(for floor: SurveyProject) {
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 200, height: 24))
        if let value = floor.slabAttenuationDb {
            field.stringValue = String(format: "%.0f", value)
        }
        let alert = NSAlert()
        alert.messageText = String(localized: "Slab loss in dB")
        alert.informativeText = String(
            localized: "Loss through this floor's slab, used by the 3D coverage prediction")
        alert.accessoryView = field
        alert.addButton(withTitle: String(localized: "Apply"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        guard alert.runModal() == .alertFirstButtonReturn,
            let typed = Double(field.stringValue.replacingOccurrences(of: ",", with: ".")),
            typed >= 0
        else { return }
        survey.setSlabAttenuation(min(typed, 60), for: floor.id)
    }

    private func floorCard(_ floor: SurveyProject, index: Int, total: Int, size: CGSize) -> some View {
        let center = CGFloat(total - 1) / 2
        let offset = CGFloat(index) - center
        // Cards shrink with the window and the stack fans out no wider than
        // the space it has, so a tall building cannot push a floor off screen.
        let cardWidth = min(300, max(150, size.width * 0.42))
        let cardHeight = cardWidth * 0.6
        let stackHeight = max(size.height - cardHeight - 40, 60)
        let step = min(max(spacing, 16), stackHeight / CGFloat(max(total, 1)))
        let stepX = min(32, max(10, (size.width - cardWidth) / CGFloat(max(total, 1)) / 2))
        return VStack(spacing: DesignToken.Spacing.tight) {
            if let image = survey.floorImage(for: floor) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: cardWidth, height: cardHeight)
                    .clipped()
                    .overlay(alignment: .topLeading) {
                        Text(floor.name)
                            .font(.caption.bold())
                            .padding(.horizontal, DesignToken.Spacing.tight)
                            .padding(.vertical, DesignToken.Spacing.tight)
                            .appCardSurface(radius: Theme.Radius.badge)
                            .padding(DesignToken.Spacing.tight)
                    }
                    .overlay {
                        if showPrediction {
                            predictionOverlay(for: floor)
                                .allowsHitTesting(false)
                        }
                    }
            } else {
                RoundedRectangle(cornerRadius: DesignToken.Radius.control)
                    .fill(Color.secondary.opacity(0.12))
                    .frame(width: cardWidth, height: cardHeight)
                    .overlay(Text(floor.name).font(Theme.Typography.cardTitle))
            }
            HStack(spacing: DesignToken.Spacing.small) {
                Text("\(floor.samples.count) pts")
                Text("\(floor.obstacles.count) rooms")
                if !floor.accessPoints.isEmpty { Text("\(floor.accessPoints.count) APs") }
                Spacer()
                slabMenu(floor)
            }
            .font(.caption2)
            .foregroundColor(.secondary)
        }
        .padding(DesignToken.Spacing.small)
        .appCardSurface()
        .shadow(color: .black.opacity(0.25), radius: 10, y: 8)
        .rotation3DEffect(.degrees(tilt), axis: (x: 1, y: 0, z: 0), perspective: 0.45)
        .offset(x: offset * stepX, y: offset * -step)
        .zIndex(Double(-index))
        .onTapGesture {
            survey.selectProject(id: floor.id)
            dismiss()
        }
        .accessibilityLabel("Floor \(floor.name), \(floor.samples.count) samples")
    }
}

/// VoiceOver audio graph for one measured-versus-predicted strip chip:
/// region 0 is measured, region 1 is predicted. A missing value is a gap,
/// not a zero, so a floor with no samples reads only its prediction.
private struct FloorDiffDescriptor: AXChartDescriptorRepresentable {
    let comparison: SurveyFloorComparison

    func makeChartDescriptor() -> AXChartDescriptor {
        let points = comparison.accessibilityPoints
        let yAxis = AXNumericDataAxisDescriptor(
            title: "dBm",
            range: -100...(-20),
            gridlinePositions: []
        ) { value in "\(Int(value.rounded())) dBm" }
        let xAxis = AXNumericDataAxisDescriptor(
            title: "",
            range: 0...1,
            gridlinePositions: []
        ) { value in
            switch Int(value.rounded()) {
            case 0: return String(localized: "Measured")
            default: return String(localized: "Predicted")
            }
        }
        let title = comparison.floorName
        return AXChartDescriptor(
            title: title,
            summary: title,
            xAxis: xAxis,
            yAxis: yAxis,
            additionalAxes: [],
            series: [
                AXDataSeriesDescriptor(
                    name: title,
                    isContinuous: true,
                    dataPoints: points.map { point in
                        let name =
                            Int(point.region.rounded()) == 0
                            ? String(localized: "Measured") : String(localized: "Predicted")
                        return AXDataPoint(
                            x: point.region,
                            y: point.dbm,
                            label: "\(name), \(Int(point.dbm.rounded())) dBm")
                    })
            ])
    }
}
