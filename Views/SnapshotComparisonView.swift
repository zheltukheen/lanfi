import AppKit
import Combine
import SwiftUI

extension ScanDiffVerdict.Severity {
    var color: Color {
        switch self {
        case .unexpected: return AppPalette.danger
        case .attention: return AppPalette.warning
        case .expected: return AppPalette.ok
        }
    }
}
import UniformTypeIdentifiers

/// G5: save the scan under a name, then compare two snapshots to see what
/// changed — the before/after story an AP firmware update or a channel change
/// needs. Local files only.
struct SnapshotComparisonView: View {
    @ObservedObject var viewModel: AnalyzerViewModel

    @State private var snapshots: [ScanSnapshot] = []
    @State private var beforeID: UUID?
    @State private var afterID: UUID?
    @State private var label = ""
    @State private var errorMessage: String?

    private let store = ScanSnapshotStore()

    /// Column widths of the three comparison tables. The same SSID field was
    /// drawn at 120 pt in one table and 160 pt in the other two, so the names
    /// did not line up between sections.
    private let ssidColumn: CGFloat = 160
    private let bssidColumn: CGFloat = 130
    private let detailColumn: CGFloat = 150
    private let securityColumn: CGFloat = 110
    private let iconColumn: CGFloat = 18

    private var before: ScanSnapshot? { snapshots.first { $0.id == beforeID } }
    private var after: ScanSnapshot? { snapshots.first { $0.id == afterID } }

    private var diff: ScanSnapshotDiff? {
        guard let before, let after, before.id != after.id else { return nil }
        return ScanSnapshotDiff.compare(before: before, after: after)
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            if snapshots.count < 2 {
                emptyState
            } else {
                comparison
            }
            Divider()
            footer
        }
        .frame(minWidth: 760, minHeight: 520)
        .onAppear { reload() }
        .onReceive(NotificationCenter.default.publisher(for: .lanFiSnapshotsChanged)) { _ in
            reload()
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: DesignToken.Spacing.medium) {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                Text("Scan snapshots")
                    .font(Theme.Typography.heading)
                Text(
                    "Save the visible scan under a name, then compare two of them. A is the older scan, B the newer one."
                )
                .font(.caption)
                .foregroundColor(.secondary)
            }
            Spacer()
            TextField("Snapshot name", text: $label)
                .textFieldStyle(.roundedBorder)
                .frame(width: 200)
            Button("Save current scan") { saveCurrent() }
                .disabled(viewModel.networks.isEmpty)
                .help(
                    viewModel.networks.isEmpty
                        ? "Run a scan first" : "Saves the \(viewModel.networks.count) visible networks")
        }
        .padding(DesignToken.Spacing.card)
    }

    private var emptyState: some View {
        AppEmptyState(
            icon: "square.stack.3d.up",
            title: Text("Two snapshots are needed to compare"),
            message: Text(
                "Take one before a change and one after it — an AP firmware update, a channel move, a new mesh node. Each snapshot stores BSSID, SSID, band, channel, width, security, signal and vendor."
            ),
            details: {
                VStack(spacing: DesignToken.Spacing.tight) {
                    if !snapshots.isEmpty {
                        Text("Saved: \(snapshots.count) of 2 needed")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    if let errorMessage {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundColor(AppPalette.danger)
                    }
                }
            }
        )
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var comparison: some View {
        VStack(alignment: .leading, spacing: 0) {
            pickers
            if let diff {
                summary(diff)
                verdictSection(diff)
                Divider()
                diffList(diff)
            } else {
                Text("Pick two different snapshots to see the difference.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }

    private var pickers: some View {
        HStack(spacing: DesignToken.Spacing.card) {
            Picker("A · before", selection: $beforeID) {
                ForEach(snapshots) { snapshot in
                    Text(snapshot.label).tag(Optional(snapshot.id))
                }
            }
            .frame(maxWidth: 260)
            Picker("B · after", selection: $afterID) {
                ForEach(snapshots) { snapshot in
                    Text(snapshot.label).tag(Optional(snapshot.id))
                }
            }
            .frame(maxWidth: 260)
            Spacer()
            if let after {
                Button("Delete B") { delete(after) }
                    .help("Removes \(after.label) from disk")
            }
        }
        .padding(.horizontal, DesignToken.Spacing.card)
        .padding(.vertical, DesignToken.Spacing.medium)
    }

    private func summary(_ diff: ScanSnapshotDiff) -> some View {
        HStack(spacing: DesignToken.Spacing.section) {
            metric("Added", diff.added.count, AppPalette.ok)
            metric("Removed", diff.removed.count, AppPalette.danger)
            metric("Changed", diff.changed.count, AppPalette.warning)
            Spacer()
            if let before, let after {
                Text(
                    "\(before.label) → \(after.label) · ±\(diff.rssiThreshold) dBm counts as a signal change"
                )
                .font(.caption2)
                .foregroundColor(.secondary)
            }
        }
        .padding(.horizontal, DesignToken.Spacing.card)
        .padding(.bottom, DesignToken.Spacing.small)
    }

    /// G5: the diff says what changed; the verdict says whether anybody would
    /// have meant it. Unexpected findings come first, so the one thing to look
    /// at is not buried under channel moves.
    @ViewBuilder
    private func verdictSection(_ diff: ScanSnapshotDiff) -> some View {
        let verdict = diff.verdict()
        if !verdict.isEmpty {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                HStack(spacing: DesignToken.Spacing.small) {
                    Text("Verdict")
                        .font(.caption.bold())
                    Text(
                        String(
                            format: String(
                                localized: "%lld unexpected · %lld to check · %lld expected"),
                            verdict.unexpectedCount, verdict.attentionCount,
                            verdict.expectedCount)
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    Spacer()
                }
                ForEach(verdict.findings) { finding in
                    HStack(spacing: DesignToken.Spacing.small) {
                        Image(systemName: severityIcon(finding.severity))
                            .font(.caption2)
                            .foregroundColor(finding.severity.color)
                            .frame(width: iconColumn)
                        Text(verdictTitle(finding.kind))
                            .font(.caption)
                            .frame(width: detailColumn, alignment: .leading)
                            .lineLimit(1)
                        Text(finding.ssid.isEmpty ? "Hidden" : finding.ssid)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .frame(width: ssidColumn, alignment: .leading)
                            .lineLimit(1)
                        Text(finding.bssid)
                            .font(.caption2.monospaced())
                            .foregroundColor(.secondary)
                            .frame(width: bssidColumn, alignment: .leading)
                        if !finding.from.isEmpty || !finding.to.isEmpty {
                            Text("\(finding.from) → \(finding.to)")
                                .font(.caption2)
                                .lineLimit(1)
                        }
                        Spacer()
                    }
                }
            }
            .padding(.horizontal, DesignToken.Spacing.card)
            .padding(.bottom, DesignToken.Spacing.small)
        }
    }

    private func severityIcon(_ severity: ScanDiffVerdict.Severity) -> String {
        switch severity {
        case .unexpected: return "exclamationmark.triangle.fill"
        case .attention: return "exclamationmark.circle.fill"
        case .expected: return "checkmark.circle.fill"
        }
    }

    private func verdictTitle(_ kind: ScanDiffVerdict.Kind) -> String {
        switch kind {
        case .securityWeakened: return String(localized: "Security weakened")
        case .securityStrengthened: return String(localized: "Security strengthened")
        case .securityChanged: return String(localized: "Security changed")
        case .channelChanged: return String(localized: "Channel changed")
        case .bandwidthNarrowed: return String(localized: "Bandwidth narrowed")
        case .bandwidthWidened: return String(localized: "Bandwidth widened")
        case .bandChanged: return String(localized: "Band changed")
        case .generationChanged: return String(localized: "Radio generation changed")
        case .ssidRenamed: return String(localized: "SSID renamed")
        case .signalDropped: return String(localized: "Signal dropped")
        case .signalImproved: return String(localized: "Signal improved")
        case .appeared: return String(localized: "New network appeared")
        case .disappeared: return String(localized: "Network disappeared")
        }
    }

    private func metric(_ title: String, _ value: Int, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
            Text(title)
                .font(.caption2)
                .foregroundColor(.secondary)
            Text("\(value)")
                .font(Theme.Typography.leadingGlyph.monospacedDigit())
                .foregroundColor(value == 0 ? .secondary : tint)
        }
    }

    private func diffList(_ diff: ScanSnapshotDiff) -> some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                if diff.isEmpty {
                    Text("No structural difference: same BSSIDs, channels, widths and security.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .padding(DesignToken.Spacing.card)
                }
                if !diff.added.isEmpty {
                    sectionHeader("Added")
                    ForEach(diff.added) { network in
                        networkRow(network, tint: AppPalette.ok)
                    }
                    Divider()
                }
                if !diff.removed.isEmpty {
                    sectionHeader("Removed")
                    ForEach(diff.removed) { network in
                        networkRow(network, tint: AppPalette.danger)
                    }
                    Divider()
                }
                if !diff.changed.isEmpty {
                    sectionHeader("Changed")
                    ForEach(diff.changed) { change in
                        HStack(spacing: DesignToken.Spacing.small) {
                            Image(systemName: "arrow.left.arrow.right")
                                .foregroundColor(AppPalette.warning)
                                .frame(width: iconColumn)
                            Text(change.ssid)
                                .font(.caption)
                                .frame(width: ssidColumn, alignment: .leading)
                                .lineLimit(1)
                            Text(change.bssid)
                                .font(.caption2.monospaced())
                                .foregroundColor(.secondary)
                                .frame(width: bssidColumn, alignment: .leading)
                            Text(change.summary)
                                .font(.caption2)
                            Spacer()
                        }
                        .padding(.horizontal, DesignToken.Spacing.card)
                        .padding(.vertical, DesignToken.Spacing.tight)
                    }
                    Divider()
                }
            }
        }
    }

    private func sectionHeader(_ title: String) -> some View {
        Text(title.uppercased())
            .font(.caption2.bold())
            .foregroundColor(.secondary)
            .padding(.horizontal, DesignToken.Spacing.card)
            .padding(.top, DesignToken.Spacing.small)
            .padding(.bottom, DesignToken.Spacing.hairline)
    }

    private func networkRow(_ network: ScanSnapshotNetwork, tint: Color) -> some View {
        HStack(spacing: DesignToken.Spacing.small) {
            Circle()
                .fill(tint)
                .frame(width: DesignToken.Layout.statusDot, height: DesignToken.Layout.statusDot)
            Text(network.ssid.isEmpty ? "Hidden" : network.ssid)
                .font(.caption)
                .frame(width: ssidColumn, alignment: .leading)
                .lineLimit(1)
            Text(network.bssid)
                .font(.caption2.monospaced())
                .foregroundColor(.secondary)
                .frame(width: bssidColumn, alignment: .leading)
            Text("\(network.band) · ch \(network.channel) · \(network.widthMHz) MHz")
                .font(.caption2)
                .frame(width: detailColumn, alignment: .leading)
            Text(network.security)
                .font(.caption2)
                .frame(width: securityColumn, alignment: .leading)
                .lineLimit(1)
            Text("\(network.rssi) dBm")
                .font(.caption2.monospacedDigit())
                .foregroundColor(.secondary)
            Spacer()
        }
        .padding(.horizontal, DesignToken.Spacing.card)
        .padding(.vertical, DesignToken.Spacing.tight)
    }

    private var footer: some View {
        HStack(spacing: DesignToken.Spacing.compact) {
            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundColor(AppPalette.danger)
                    .lineLimit(2)
            } else {
                Text("\(snapshots.count) saved locally · \(ScanSnapshotStore.defaultURL.path)")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            Spacer()
            Menu("Open in table") {
                Button(before.map { "A: \($0.label)" } ?? "A") {
                    if let before { viewModel.openSnapshot(before) }
                }
                .disabled(before == nil)
                Button(after.map { "B: \($0.label)" } ?? "B") {
                    if let after { viewModel.openSnapshot(after) }
                }
                .disabled(after == nil)
            }
            .fixedSize()
            Button("Export diff CSV…") { exportCSV() }
                .disabled(diff == nil)
        }
        .padding(.horizontal, DesignToken.Spacing.card)
        .padding(.vertical, DesignToken.Spacing.small)
    }

    // MARK: - Actions

    private func reload() {
        snapshots = store.load().sorted { $0.createdAt < $1.createdAt }
        if beforeID == nil || !snapshots.contains(where: { $0.id == beforeID }) {
            beforeID = snapshots.first?.id
        }
        if afterID == nil || !snapshots.contains(where: { $0.id == afterID }) {
            afterID = snapshots.last?.id
        }
        if snapshots.count >= 2, beforeID == afterID {
            beforeID = snapshots.dropLast().last?.id ?? snapshots.first?.id
        }
    }

    private func saveCurrent() {
        guard !viewModel.networks.isEmpty else { return }
        let name = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let snapshot = ScanSnapshotBuilder.snapshot(
            label: name.isEmpty ? ScanSnapshotActions.defaultLabel() : name,
            networks: viewModel.networks)
        do {
            try store.add(snapshot)
            label = ""
            errorMessage = nil
            reload()
            afterID = snapshot.id
        } catch {
            errorMessage = String(format: String(localized: "Comparison failed: %@"), error.localizedDescription)
        }
    }

    private func delete(_ snapshot: ScanSnapshot) {
        do {
            try store.delete(id: snapshot.id)
            errorMessage = nil
            beforeID = nil
            afterID = nil
            reload()
        } catch {
            errorMessage = String(format: String(localized: "Comparison failed: %@"), error.localizedDescription)
        }
    }

    private func exportCSV() {
        guard let diff else { return }
        let panel = NSSavePanel()
        panel.title = String(localized: "Export snapshot diff")
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "LanFi-snapshot-diff.csv"
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try diff.csv.write(to: url, atomically: true, encoding: .utf8)
            errorMessage = nil
        } catch {
            errorMessage = String(format: String(localized: "Comparison failed: %@"), error.localizedDescription)
        }
    }
}
