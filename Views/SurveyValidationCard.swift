import SwiftUI

/// G9: the requirement is off until chosen, and the verdict is computed from the
/// same samples the heatmap draws. Every control used to spell out its own
/// get/mutate/update binding; the two helpers below own that shape, so adding a
/// threshold is one line and cannot forget to persist the change.
struct SurveyValidationCard: View {
    @ObservedObject var survey: SurveyViewModel
    let samples: [SurveySample]

    private var requirement: SurveyRequirement { survey.requirement }

    private var report: SurveyValidationReport? {
        SurveyValidator.evaluate(samples: samples, requirement: requirement)
    }

    var body: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.micro) {
                SectionLabel("Pass/fail")
                Toggle("Validate against requirement", isOn: binding(\.isEnabled))
                    .font(.caption2)
                    .toggleStyle(.switch)
                    .controlSize(.mini)

                if requirement.isEnabled {
                    Stepper(value: binding(\.minRSSI), in: (-90)...(-40)) {
                        Text("Min RSSI \(requirement.minRSSI) dBm")
                            .font(.caption2.monospacedDigit())
                    }
                    // G9: each band can hold a different floor; a band without
                    // an override follows the general value above.
                    ForEach([WiFiBand.band24, .band5, .band6], id: \.rawValue) { band in
                        Stepper(value: bandBinding(band), in: (-90)...(-40)) {
                            Text("\(band.label) ≥ \(requirement.minimumRSSI(band: band.label)) dBm")
                                .font(.caption2.monospacedDigit())
                        }
                    }
                    Toggle(
                        "Check throughput",
                        isOn: optionalDoubleToggle(\.minThroughputMbps, default: 50)
                    )
                    .font(.caption2)
                    if requirement.judgesThroughput {
                        Stepper(
                            value: optionalDoubleValue(\.minThroughputMbps, default: 50),
                            in: 5...500, step: 5
                        ) {
                            Text("Min \(Int(requirement.minThroughputMbps ?? 50)) Mbps")
                                .font(.caption2.monospacedDigit())
                        }
                    }
                    Toggle(
                        "Check latency",
                        isOn: optionalDoubleToggle(\.maxLatencyMilliseconds, default: 100)
                    )
                    .font(.caption2)
                    if requirement.judgesLatency {
                        Stepper(
                            value: optionalDoubleValue(\.maxLatencyMilliseconds, default: 100),
                            in: 10...300, step: 10
                        ) {
                            Text("Max \(Int(requirement.maxLatencyMilliseconds ?? 100)) ms")
                                .font(.caption2.monospacedDigit())
                        }
                    }
                    Toggle("Check SNR", isOn: optionalToggle(\.minSNR, default: 25))
                        .font(.caption2)
                    if requirement.judgesSNR {
                        Stepper(value: optionalValue(\.minSNR, default: 25), in: 5...45, step: 5) {
                            Text("Min SNR \(requirement.minSNR ?? 25) dB")
                                .font(.caption2.monospacedDigit())
                        }
                    }
                    Text(requirement.summary)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let roaming = RoamingSimulator.simulate(project: survey.project) {
                        Text("Roaming simulation: \(roaming.summary)")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                        Text(
                            "Predicted from the placed APs with a \(Int(roaming.hysteresisDb)) dB roam margin; a warning, not a device simulation."
                        )
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    }
                    Divider()
                    if let report {
                        Text(report.verdict)
                            .font(Theme.Typography.captionEmphasis)
                            .foregroundColor(report.isPassing ? AppPalette.ok : AppPalette.warning)
                        if let worst = report.worstRegion {
                            Text("Worst: \(worst)")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                        let unmeasured = max(
                            report.unmeasuredThroughput, report.unmeasuredLatency)
                        if unmeasured > 0 {
                            Text(
                                "\(unmeasured) points have no throughput/latency measurement and are not judged on it."
                            )
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        if report.unmeasuredSNR > 0 {
                            Text(
                                "\(report.unmeasuredSNR) points have no noise floor and are not judged on SNR."
                            )
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        }
                    } else {
                        Text("Record points to see a verdict.")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                } else {
                    Text(
                        "Off by default. Turn it on to judge sampled points against your own thresholds; the PDF and HTML report then carry the verdict."
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    // MARK: - Requirement bindings

    private func update(_ change: (inout SurveyRequirement) -> Void) {
        var updated = survey.requirement
        change(&updated)
        survey.updateRequirement(updated)
    }

    private func binding<T>(_ keyPath: WritableKeyPath<SurveyRequirement, T>) -> Binding<T> {
        Binding(
            get: { survey.requirement[keyPath: keyPath] },
            set: { value in update { $0[keyPath: keyPath] = value } })
    }

    /// An optional threshold that the toggle switches on with `fallback` and
    /// off by clearing, so "check latency" and "max latency" stay consistent.
    private func optionalToggle(
        _ keyPath: WritableKeyPath<SurveyRequirement, Int?>, default fallback: Int
    ) -> Binding<Bool> {
        Binding(
            get: { survey.requirement[keyPath: keyPath] != nil },
            set: { enabled in update { $0[keyPath: keyPath] = enabled ? fallback : nil } })
    }

    private func optionalValue(
        _ keyPath: WritableKeyPath<SurveyRequirement, Int?>, default fallback: Int
    ) -> Binding<Int> {
        Binding(
            get: { survey.requirement[keyPath: keyPath] ?? fallback },
            set: { value in update { $0[keyPath: keyPath] = value } })
    }

    private func optionalDoubleToggle(
        _ keyPath: WritableKeyPath<SurveyRequirement, Double?>, default fallback: Double
    ) -> Binding<Bool> {
        Binding(
            get: { survey.requirement[keyPath: keyPath] != nil },
            set: { enabled in update { $0[keyPath: keyPath] = enabled ? fallback : nil } })
    }

    private func optionalDoubleValue(
        _ keyPath: WritableKeyPath<SurveyRequirement, Double?>, default fallback: Double
    ) -> Binding<Double> {
        Binding(
            get: { survey.requirement[keyPath: keyPath] ?? fallback },
            set: { value in update { $0[keyPath: keyPath] = value } })
    }

    private func bandBinding(_ band: WiFiBand) -> Binding<Int> {
        Binding(
            get: { survey.requirement.minimumRSSI(band: band.label) },
            set: { value in
                update { $0.setMinimumRSSI(value, band: band.label) }
            })
    }
}
