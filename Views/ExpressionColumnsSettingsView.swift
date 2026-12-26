import SwiftUI

struct ExpressionColumnsSettingsView: View {
    @ObservedObject var viewModel: AnalyzerViewModel
    @State private var columns: [ExpressionColumn] = []

    var body: some View {
        Form {
            Section("Custom expression columns") {
                Text(
                    "Tokens: {ssid} {bssid} {vendor} {signal} {noise} {snr} {channel} {band} {width} {security} {quality} {clients} {utilization} {generation} {apname}"
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                ForEach(Array(columns.enumerated()), id: \.element.id) { index, _ in
                    VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                        HStack {
                            TextField("Column name", text: nameBinding(index))
                                .textFieldStyle(.roundedBorder)
                            Button(role: .destructive) {
                                let column = columns[index]
                                columns.remove(at: index)
                                viewModel.deleteExpressionColumn(column)
                            } label: {
                                Image(systemName: "trash")
                            }
                            .accessibilityLabel("Delete expression column")
                            .buttonStyle(.borderless)
                        }
                        TextField("Template, e.g. {ssid} · {signal} dBm", text: templateBinding(index))
                            .textFieldStyle(.roundedBorder)
                            .onSubmit { viewModel.updateExpressionColumn(columns[index]) }
                        Text(previewText(for: columns[index]))
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                    .padding(DesignToken.Spacing.tight)
                    .appCardSurface(
                        radius: Theme.Radius.control, fill: Theme.Surface.panel)
                }
                Button {
                    let column = ExpressionColumn(id: UUID(), name: "Custom", template: "{ssid} · {signal} dBm")
                    columns.append(column)
                    viewModel.addExpressionColumn(name: column.name, template: column.template)
                } label: {
                    Label("Add expression column", systemImage: "plus")
                }
            }
        }
        .formStyle(.grouped)
        .padding(DesignToken.Spacing.large)
        .onAppear { columns = viewModel.expressionColumns }
    }

    private func previewText(for column: ExpressionColumn) -> String {
        guard let network = viewModel.networks.max(by: { $0.signal < $1.signal }) else {
            return String(localized: "Preview needs a scan.")
        }
        let metrics = viewModel.analysis.metrics(for: network.id)
        let rendered = ExpressionEvaluator.evaluate(
            column.template, network: network, metrics: metrics)
        return String(format: String(localized: "Preview: %@"), rendered)
    }

    private func nameBinding(_ index: Int) -> Binding<String> {
        Binding(
            get: { columns[index].name },
            set: {
                columns[index].name = $0
                viewModel.updateExpressionColumn(columns[index])
            }
        )
    }

    private func templateBinding(_ index: Int) -> Binding<String> {
        Binding(
            get: { columns[index].template },
            set: {
                columns[index].template = $0
                viewModel.updateExpressionColumn(columns[index])
            }
        )
    }
}
