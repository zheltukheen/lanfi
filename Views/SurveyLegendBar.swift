import SwiftUI

/// The heatmap legend strip: the layer picker, the ramp or swatches that match
/// the layer's own direction, and the notes that say where the colours come
/// from. It only needs the layer, the scale, the availability and the two
/// display toggles, so it lives apart from the survey view that used to own it.
struct SurveyLegendBar: View {
    @Binding var heatLayer: SurveyHeatLayer
    @Binding var showsHeatmap: Bool
    @Binding var heatOpacity: Double
    let heatScale: HeatPalette.Scale
    let isPredictive: Bool
    let availability: SurveyHeatAvailability
    let requirement: SurveyRequirement?
    @Binding var manualRange: SurveyHeatRange?
    /// The 802.11 generations the walk actually recorded, so seven swatches do
    /// not crowd the strip for a walk that only saw two.
    var phyStandards: [WiFiStandard] = []
    var bandScope: SurveyBandScope = .all
    @State private var showsRangeEditor = false

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
            HStack(spacing: DesignToken.Spacing.micro) {
                Button {
                    showsHeatmap.toggle()
                } label: {
                    Image(systemName: showsHeatmap ? "eye" : "eye.slash")
                }
                .buttonStyle(.borderless)
                .help(
                    showsHeatmap
                        ? LocalizedStringKey("Hide heatmap") : LocalizedStringKey("Show heatmap"))

                Picker("Layer", selection: $heatLayer) {
                    ForEach(SurveyHeatLayer.allCases) { layer in
                        Text(layer.title).tag(layer)
                    }
                }
                .labelsHidden()
                .controlSize(.small)
                .frame(minWidth: 100, idealWidth: 124, maxWidth: 160)

                Slider(value: $heatOpacity, in: 0.1...1)
                    .frame(width: 70)
                    .help("Heatmap opacity")

                Spacer(minLength: 0)
            }

            if showsHeatmap {
                HStack(spacing: DesignToken.Spacing.micro) {
                    scaleLegend
                }
            }
            notes
        }
        .padding(DesignToken.Spacing.small)
        .appCardSurface(radius: Theme.Radius.control)
    }

    @ViewBuilder
    private var scaleLegend: some View {
        switch heatLayer.legendStyle {
        case .bandSwatches:
            ForEach(SurveyHeatLayer.categoricalBands, id: \.rawValue) { band in
                HStack(spacing: DesignToken.Spacing.tight) {
                    RoundedRectangle(cornerRadius: Theme.Radius.tiny)
                        .fill(surveyBandColor(band.rawValue))
                        .frame(width: 10, height: 7)
                    Text(bandLegendTitle(band))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
            }
        case .generationSwatches:
            ForEach(phyStandards, id: \.rawValue) { standard in
                swatch(phyColor(standard), standard.label)
            }
        case .passIssue:
            swatch(AppPalette.ok, String(localized: "Pass"))
            swatch(AppPalette.danger, String(localized: "Issue"))
        case .ramp:
            Text("\(Int(heatScale.lower))")
                .font(.caption2).foregroundColor(.secondary)
            LinearGradient(
                stops: gradientStops,
                startPoint: .leading,
                endPoint: .trailing
            )
            .frame(width: 110, height: 7)
            .clipShape(Capsule())
            Text(
                heatLayer.unit.isEmpty
                    ? "\(Int(heatScale.upper))"
                    : "\(Int(heatScale.upper)) \(heatLayer.unit)"
            )
            .font(.caption2)
            .foregroundColor(.secondary)
            Button {
                showsRangeEditor = true
            } label: {
                Image(systemName: "slider.horizontal.3")
            }
            .buttonStyle(.borderless)
            .help("Heatmap range")
            .popover(isPresented: $showsRangeEditor) { rangeEditor }
            if manualRange != nil {
                Text("· manual range").font(.caption2).foregroundColor(.secondary)
            } else if heatScale.isMeasured {
                Text("· measured scale").font(.caption2).foregroundColor(.secondary)
            }
            if !isPredictive {
                Text("· grey = no measurement").font(.caption2).foregroundColor(.secondary)
            }
        }
    }

    private var rangeEditor: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            Toggle(
                "Automatic range",
                isOn: Binding(
                    get: { manualRange == nil },
                    set: { automatic in
                        if automatic {
                            manualRange = nil
                        } else if manualRange == nil {
                            manualRange = SurveyHeatRange(
                                lower: heatScale.lower, upper: heatScale.upper)
                        }
                    }))
            if let range = manualRange {
                HStack {
                    Text("Minimum")
                    TextField(
                        "Minimum",
                        value: Binding(
                            get: { range.lower },
                            set: {
                                manualRange = SurveyHeatRange(
                                    lower: min($0, range.upper - 1), upper: range.upper)
                            }),
                        format: .number
                    )
                    .labelsHidden()
                    .frame(width: 80)
                }
                HStack {
                    Text("Maximum")
                    TextField(
                        "Maximum",
                        value: Binding(
                            get: { range.upper },
                            set: {
                                manualRange = SurveyHeatRange(
                                    lower: range.lower, upper: max($0, range.lower + 1))
                            }),
                        format: .number
                    )
                    .labelsHidden()
                    .frame(width: 80)
                }
            }
            Text("The manual range applies to this layer only.")
                .font(.caption2)
                .foregroundColor(.secondary)
        }
        .padding()
        .frame(width: 240)
    }

    private var notes: some View {
        Group {
            Text(sourceNote)
                .font(.caption2)
                .foregroundColor(.secondary)
            if heatLayer.appliesWallLoss {
                Text("· walls/rooms applied").font(.caption2).foregroundColor(.secondary)
            }
            if heatLayer == .issues, let requirement, requirement.isEnabled {
                Text("· \(requirement.summary)")
                    .font(.caption2)
                    .foregroundColor(.secondary)
            }
            if bandScope != .all {
                Text("· " + bandScope.title).font(.caption2).foregroundColor(.secondary)
            }
            if let hint = availability.explanation {
                Text("· \(hint)")
                    .font(.caption2)
                    .foregroundColor(AppPalette.warning)
            }
            if isPredictive {
                Text("· predictive").font(.caption2).foregroundColor(AppPalette.info)
            }
        }
    }

    private func phyColor(_ standard: WiFiStandard) -> Color {
        let (r, g, b) = HeatPalette.phyRGB(standard.rawValue)
        return Color(red: r, green: g, blue: b)
    }

    private var sourceNote: String {
        if heatLayer.isCategorical {
            if heatLayer == .generation {
                return String(localized: "· from survey points")
            }
            return isPredictive
                ? String(localized: "· from placed APs") : String(localized: "· from survey points")
        }
        if heatLayer == .throughput && isPredictive {
            return String(localized: "· estimated from measured curve")
        }
        return heatLayer.isMeasured
            ? String(localized: "· from survey points")
            : String(localized: "· from placed APs")
    }

    private func swatch(_ color: Color, _ title: String) -> some View {
        HStack(spacing: DesignToken.Spacing.tight) {
            RoundedRectangle(cornerRadius: Theme.Radius.tiny)
                .fill(color)
                .frame(width: 10, height: 7)
            Text(title)
                .font(.caption2)
                .foregroundColor(.secondary)
        }
    }

    private var gradientStops: [Gradient.Stop] {
        let stops = HeatPalette.gradientStops(
            count: 5, reversed: !heatLayer.higherIsBetter)
        return stops.enumerated().map { index, t in
            let rgb = HeatPalette.interpolate(t: t)
            return Gradient.Stop(
                color: Color(red: rgb.r, green: rgb.g, blue: rgb.b),
                location: Double(index) / Double(max(1, stops.count - 1)))
        }
    }
}

/// Band colours are shared by the legend swatches and the categorical heatmap,
/// so one function keeps "what 5 GHz looks like" consistent in both.
func surveyBandColor(_ band: Int) -> Color {
    let (r, g, b) = HeatPalette.bandRGB(band)
    return Color(red: r, green: g, blue: b)
}
