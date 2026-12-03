import SwiftUI

/// The heatmap legend strip: the layer picker, either the dBm ramp or the band
/// swatches, and the notes that say where the colours come from. It only needs
/// the layer, the scale and two flags, so it lives apart from the survey view
/// that used to own it.
struct SurveyLegendBar: View {
    @Binding var heatLayer: SurveyHeatLayer
    let heatScale: HeatPalette.Scale
    let isPredictive: Bool
    let requirementEnabled: Bool

    var body: some View {
        HStack(spacing: 6) {
            Picker("Layer", selection: $heatLayer) {
                ForEach(SurveyHeatLayer.allCases) { layer in
                    Text(layer.title).tag(layer)
                }
            }
            .labelsHidden()
            .controlSize(.small)
            .frame(width: 124)
            if heatLayer.isCategorical {
                ForEach(SurveyHeatLayer.categoricalBands, id: \.rawValue) { band in
                    HStack(spacing: 3) {
                        RoundedRectangle(cornerRadius: Theme.Radius.tiny)
                            .fill(surveyBandColor(band.rawValue))
                            .frame(width: 10, height: 7)
                        Text(surveyBandLegendTitle(band))
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
            } else {
                Text("\(Int(heatScale.lower))")
                    .font(.caption2).foregroundColor(.secondary)
                LinearGradient(
                    colors: [.red, .orange, .yellow, .green], startPoint: .leading,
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
                if heatScale.isMeasured {
                    Text("· measured scale").font(.caption2).foregroundColor(.secondary)
                }
                if !isPredictive {
                    Text("· grey = no measurement").font(.caption2).foregroundColor(.secondary)
                }
            }
            Text(
                heatLayer.isCategorical
                    ? (isPredictive ? "· from placed APs" : "· from survey points")
                    : (heatLayer == .throughput && isPredictive
                        ? "· estimated from measured curve"
                        : (heatLayer.isMeasured ? "· from survey points" : "· from placed APs"))
            )
            .font(.caption2)
            .foregroundColor(.secondary)
            Text("· walls/rooms -8 dB").font(.caption2).foregroundColor(.secondary)
            if isPredictive { Text("· predictive").font(.caption2).foregroundColor(.purple) }
            if requirementEnabled {
                Text("· red ring = fails requirement").font(.caption2).foregroundColor(.red)
            }
        }
        .padding(DesignToken.Spacing.small)
        .appCardSurface(radius: Theme.Radius.control)
    }
}

/// Band colours are shared by the legend swatches and the categorical heatmap,
/// so one function keeps "what 5 GHz looks like" consistent in both.
func surveyBandColor(_ band: Int) -> Color {
    let (r, g, b) = HeatPalette.bandRGB(band)
    return Color(red: r, green: g, blue: b)
}

func surveyBandLegendTitle(_ band: WiFiBand) -> String {
    switch band {
    case .band24: return String(localized: "2.4 GHz")
    case .band5: return String(localized: "5 GHz")
    case .band6: return String(localized: "6 GHz")
    case .unknown: return String(localized: "Other")
    }
}
