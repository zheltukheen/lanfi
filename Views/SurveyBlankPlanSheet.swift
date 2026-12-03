import SwiftUI

/// Creates a hand-drawn plan: real metre dimensions, no image import.
struct BlankPlanSheet: View {
    @ObservedObject var survey: SurveyViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var width = "12"
    @State private var height = "8"

    private var widthValue: Double? {
        Double(width.replacingOccurrences(of: ",", with: "."))
    }

    private var heightValue: Double? {
        Double(height.replacingOccurrences(of: ",", with: "."))
    }

    private var isValid: Bool {
        guard let widthValue, let heightValue else { return false }
        return (3...200).contains(widthValue) && (3...200).contains(heightValue)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("New blank plan").font(.title3.bold())
            Text(
                "A metre grid you can draw on: add walls and rooms, place predictive APs and click to record signal. No floor-plan image needed."
            )
            .font(.caption)
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)

            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 10) {
                GridRow {
                    Text("Name").font(.caption).foregroundColor(.secondary)
                    TextField(survey.project.name, text: $name)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 260)
                }
                GridRow {
                    Text("Width (m)").font(.caption).foregroundColor(.secondary)
                    TextField("12", text: $width)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 100)
                }
                GridRow {
                    Text("Height (m)").font(.caption).foregroundColor(.secondary)
                    TextField("8", text: $height)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 100)
                }
            }

            Text("3–200 m per side. You can recalibrate later from Structure → Calibrate Scale.")
                .font(.caption2)
                .foregroundColor(.secondary)

            HStack {
                Button("Cancel") { dismiss() }
                    .keyboardShortcut(.cancelAction)
                Spacer()
                Button("Create Plan") {
                    guard let widthValue, let heightValue else { return }
                    survey.createBlankPlan(
                        name: name, widthMeters: widthValue, heightMeters: heightValue)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(!isValid)
            }
        }
        .padding(DesignToken.Layout.sheetPadding)
        .frame(width: DesignToken.Layout.sheetWidthCompact)
    }
}
