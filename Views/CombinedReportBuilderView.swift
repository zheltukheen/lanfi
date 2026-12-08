import LanFiCore
import SwiftUI

/// Chooses the sections of the combined handover report and exports it in any
/// of the three formats. The report value is rebuilt from the live app state,
/// so the counts beside each toggle are what the file will contain.
struct CombinedReportBuilderView: View {
    @ObservedObject var viewModel: AnalyzerViewModel
    @ObservedObject var survey: SurveyViewModel
    @ObservedObject var diagnostics: DiagnosticsViewModel

    @State private var options = CombinedReportOptions.all
    @AppStorage(AppSettingsKey.combinedReportOptions.rawValue) private var optionsJSON = ""

    var body: some View {
        Form {
            Section("Sections") {
                toggle("Scan", \.scan, count: report.scan.count)
                toggle("Survey", \.survey, count: report.survey == nil ? 0 : 1)
                toggle("Survey bands", \.bands, count: report.bands.count)
                toggle("Security", \.findings, count: report.findings.count)
                toggle("Reliability", \.reliability, count: report.reliability == nil ? 0 : 1)
                toggle("Diagnostics", \.diagnostics, count: report.diagnostics.count)
                toggle("Speed history", \.speedTests, count: report.speedTests.count)
                toggle("Monitor events", \.events, count: report.events.count)
                toggle("Decoded fields", \.decodedFields, count: report.decodedFields.count)
            }
            Section {
                Toggle("Anonymize names and addresses", isOn: $options.anonymize)
                Text(
                    "SSIDs, BSSIDs and MAC addresses become stable labels in every format."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
            } header: {
                Text("Privacy")
            }
            Section {
                HStack(spacing: DesignToken.Spacing.small) {
                    ForEach(CombinedReportExport.Format.allCases) { format in
                        Button(format.buttonTitle) {
                            CombinedReportExport.export(
                                format, report: report, options: options)
                        }
                    }
                }
                Text(
                    "\(options.enabledCount) of \(CombinedReportOptions.all.enabledCount) sections · \(report.networkCount) networks · \(report.findings.count) findings"
                )
                .font(.caption2)
                .foregroundColor(.secondary)
            } header: {
                Text("Export")
            }
        }
        .formStyle(.grouped)
        .padding(DesignToken.Spacing.medium)
        .onAppear { options = CombinedReportOptions(json: optionsJSON) }
        .onChange(of: options) { optionsJSON = $0.json }
    }

    private var report: CombinedReport {
        CombinedReportBuilder.make(
            networks: viewModel.networks,
            analysis: viewModel.analysis,
            survey: survey.project,
            diagnostics: diagnostics.report,
            speedTests: ThroughputHistoryStore().load(),
            events: viewModel.monitor.events,
            monitorSamples: viewModel.monitor.samples,
            annotations: viewModel.annotations
        )
    }

    private func toggle(
        _ title: LocalizedStringKey, _ keyPath: WritableKeyPath<CombinedReportOptions, Bool>,
        count: Int
    ) -> some View {
        Toggle(
            isOn: Binding(
                get: { options[keyPath: keyPath] },
                set: { options[keyPath: keyPath] = $0 })
        ) {
            HStack {
                Text(title)
                Spacer()
                Text("\(count)")
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.secondary)
            }
        }
    }
}
