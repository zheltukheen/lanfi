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
                    Color(nsColor: .windowBackgroundColor)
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
                    .accessibilityLabel(
                        "Measured \(comparison.measuredAverage.map(String.init) ?? "none"), predicted \(comparison.predictedAverage.map(String.init) ?? "none")"
                    )
                }
            }
            .padding(.horizontal, DesignToken.Spacing.card)
            .padding(.vertical, DesignToken.Spacing.tight)
        }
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

    private static let slabPresets: [(name: String, db: Double)] = [
        ("Drywall", 3), ("Wood", 6), ("Concrete", 15), ("Metal deck", 25),
    ]

    /// Per-floor slab material. The floor's own value wins over the “Floor
    /// loss” slider, which stays the default for floors nobody set.
    private func slabMenu(_ floor: SurveyProject) -> some View {
        Menu {
            Button("Use the default") { survey.setSlabAttenuation(nil, for: floor.id) }
            Divider()
            ForEach(Self.slabPresets, id: \.db) { preset in
                Button("\(preset.name) · \(Int(preset.db)) dB") {
                    survey.setSlabAttenuation(preset.db, for: floor.id)
                }
            }
        } label: {
            Text(
                floor.slabAttenuationDb.map {
                    String(format: String(localized: "slab %@ dB"), String(format: "%.0f", $0))
                }
                    ?? String(localized: "slab default")
            )
            .font(.caption2)
        }
        .appMenuStyle()
        .help("Loss through this floor's slab, used by the 3D coverage prediction")
    }

    private func floorCard(_ floor: SurveyProject, index: Int, total: Int, size: CGSize) -> some View {
        let center = CGFloat(total - 1) / 2
        let offset = CGFloat(index) - center
        return VStack(spacing: DesignToken.Spacing.tight) {
            if let image = survey.floorImage(for: floor) {
                Image(nsImage: image)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: 300, height: 180)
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
                    .frame(width: 300, height: 180)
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
        .offset(x: offset * 32, y: offset * -spacing)
        .zIndex(Double(-index))
        .onTapGesture {
            survey.selectProject(id: floor.id)
            dismiss()
        }
        .accessibilityLabel("Floor \(floor.name), \(floor.samples.count) samples")
    }
}
