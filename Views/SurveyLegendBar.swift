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
        HStack(spacing: DesignToken.Spacing.micro) {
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
                    HStack(spacing: DesignToken.Spacing.tight) {
                        RoundedRectangle(cornerRadius: Theme.Radius.tiny)
                            .fill(surveyBandColor(band.rawValue))
                            .frame(width: 10, height: 7)
                        Text(bandLegendTitle(band))
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
            } else {
                Text("\(Int(heatScale.lower))")
                    .font(.caption2).foregroundColor(.secondary)
                LinearGradient(
                    colors: [AppPalette.danger, AppPalette.warning, AppPalette.warning, AppPalette.ok],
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
            if isPredictive { Text("· predictive").font(.caption2).foregroundColor(AppPalette.info) }
            if requirementEnabled {
                Text("· red ring = fails requirement").font(.caption2).foregroundColor(AppPalette.danger)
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
