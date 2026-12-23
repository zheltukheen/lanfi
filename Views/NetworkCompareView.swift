import SwiftUI

/// G30 — two networks' decoded fields side by side.
///
/// The window is a diff, not two inspectors: identical values are collapsed, so
/// the reader sees exactly what changed after a firmware update, a channel move
/// or a security change.
struct NetworkCompareView: View {
    @ObservedObject var viewModel: AnalyzerViewModel

    @State private var leftID: String?
    @State private var rightID: String?
    @State private var selectedRowID: String?

    private var networks: [NetworkModel] { viewModel.networks }
    private var left: NetworkModel? { networks.first { $0.id == leftID } }
    private var right: NetworkModel? { networks.first { $0.id == rightID } }

    private var rows: [DecodedFieldDiff.Row] {
        guard let left, let right else { return [] }
        return DecodedFieldDiff.compare(left, right)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
            AppSheetHeader(
                icon: "arrow.left.arrow.right",
                title: "Compare networks",
                subtitle: "Only fields whose values differ are listed."
            )

            HStack(alignment: .top, spacing: DesignToken.Spacing.large) {
                picker("Network A", selection: $leftID)
                picker("Network B", selection: $rightID)
                Spacer(minLength: 0)
            }

            if left == nil || right == nil {
                Text("Pick two networks to compare.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120, alignment: .center)
            } else if rows.isEmpty {
                Text("No decoded-field differences between these networks.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120, alignment: .center)
            } else {
                HStack {
                    SectionLabel("Differences")
                    Spacer()
                    Text(verbatim: "\(rows.count)")
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.secondary)
                }
                AppTable(
                    columns: columns, rows: rows, initialKey: "change", ascending: true,
                    selection: $selectedRowID,
                    copyText: { rowText($0) }
                ) { row in
                    Button("Copy field name") { Clipboard.copy(row.label) }
                    Button("Copy row") { Clipboard.copy(rowText(row)) }
                }
                .frame(minHeight: 320)
            }
        }
        .appContentPadding()
        .frame(minWidth: 760, minHeight: 480, alignment: .topLeading)
        .onAppear(perform: selectDefaults)
        .onChange(of: viewModel.networks) { _ in selectDefaults() }
    }

    /// Defaults to the two strongest networks, which is what a reader wants
    /// after a scan; a selection the user has already made is left alone.
    private func selectDefaults() {
        guard !networks.isEmpty else { return }
        if leftID == nil || !networks.contains(where: { $0.id == leftID }) {
            leftID = networks.first?.id
        }
        if rightID == nil || !networks.contains(where: { $0.id == rightID }) {
            rightID = networks.dropFirst().first?.id ?? networks.first?.id
        }
    }

    private func picker(_ title: LocalizedStringKey, selection: Binding<String?>) -> some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
            Text(title)
                .font(.caption)
                .foregroundColor(.secondary)
            Picker(title, selection: selection) {
                Text("Choose…").tag(String?.none)
                ForEach(networks) { network in
                    Text(verbatim: "\(network.displaySSID) · \(network.bssid)")
                        .tag(String?.some(network.id))
                }
            }
            .labelsHidden()
            .frame(width: 300)
        }
    }

    private var columns: [AppTableColumn<DecodedFieldDiff.Row>] {
        [
            AppTableColumn(
                id: "field", title: String(localized: "Field"), minWidth: 150,
                value: { .text($0.label) }
            ) { row in
                Text(row.label).font(.caption)
            },
            AppTableColumn(
                id: "left", title: String(localized: "Network A"), minWidth: 160,
                value: { .text($0.left) }
            ) { row in
                Text(verbatim: row.left ?? "—")
                    .font(.caption.monospaced())
                    .foregroundColor(row.left == nil ? .secondary : .primary)
                    .lineLimit(2)
            },
            AppTableColumn(
                id: "right", title: String(localized: "Network B"), minWidth: 160,
                value: { .text($0.right) }
            ) { row in
                Text(verbatim: row.right ?? "—")
                    .font(.caption.monospaced())
                    .foregroundColor(row.right == nil ? .secondary : .primary)
                    .lineLimit(2)
            },
            AppTableColumn(
                id: "change", title: String(localized: "Change"), minWidth: 100,
                value: { .text(changeTitle($0.change)) }
            ) { row in
                AppBadge(
                    text: changeTitle(row.change),
                    color: row.change == .changed ? AppPalette.warning : AppPalette.info,
                    style: .pill)
            },
        ]
    }

    private func rowText(_ row: DecodedFieldDiff.Row) -> String {
        [row.label, row.left ?? "—", row.right ?? "—", changeTitle(row.change)]
            .joined(separator: "\t")
    }

    private func changeTitle(_ change: DecodedFieldDiff.Change) -> String {
        switch change {
        case .changed: return String(localized: "Changed")
        case .onlyLeft: return String(localized: "Only A")
        case .onlyRight: return String(localized: "Only B")
        }
    }
}
