import SwiftUI

/// Named copies of a floor's overlays, NetSpot's "zone variations": keep a
/// baseline, change the APs or channels, and compare without losing the old
/// walk.
struct SurveySnapshotsView: View {
    @ObservedObject var survey: SurveyViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var pendingRestore: SurveySnapshot?
    @State private var pendingDelete: SurveySnapshot?

    var body: some View {
        VStack(spacing: 0) {
            AppSheetHeader(
                icon: "clock.arrow.circlepath",
                title: "Zone variations",
                subtitle: "Named copies of this floor's measurements and structure."
            ) {
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
            HStack(spacing: DesignToken.Spacing.small) {
                TextField("Name", text: $name)
                    .textFieldStyle(.roundedBorder)
                Button("Save current") {
                    if survey.saveSnapshot(named: name) { name = "" }
                }
                .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .padding(DesignToken.Spacing.medium)
            Text(survey.statusMessage).font(.caption).foregroundColor(.secondary)
            Divider()
            if !survey.snapshots.contains(where: { $0.project.id == survey.project.id }) {
                VStack(spacing: DesignToken.Spacing.small) {
                    Image(systemName: "clock.arrow.circlepath")
                        .font(Theme.Typography.emptyStateIconSmall)
                        .foregroundColor(.secondary)
                    Text("No variations yet. Save the current survey to keep a baseline.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                        ForEach(survey.snapshots.filter { $0.project.id == survey.project.id }) { snapshot in
                            row(snapshot)
                        }
                    }
                    .padding(DesignToken.Spacing.medium)
                }
            }
        }
        .frame(minWidth: 640, minHeight: 500)
        .background(Theme.Surface.window)
        .confirmationDialog(
            "Restore this variation?",
            isPresented: Binding(
                get: { pendingRestore != nil },
                set: { if !$0 { pendingRestore = nil } }),
            presenting: pendingRestore
        ) { snapshot in
            Button("Restore", role: .destructive) {
                survey.restore(snapshot)
                pendingRestore = nil
            }
            Button("Cancel", role: .cancel) { pendingRestore = nil }
        } message: { snapshot in
            Text(
                "The current measurements and structure on this floor are replaced by “\(snapshot.name)”."
            )
        }
        .confirmationDialog(
            "Delete variation?",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }),
            presenting: pendingDelete
        ) { snapshot in
            Button("Delete", role: .destructive) {
                survey.deleteSnapshot(id: snapshot.id)
                pendingDelete = nil
            }
            Button("Cancel", role: .cancel) { pendingDelete = nil }
        } message: { snapshot in
            Text("“\(snapshot.name)” will be removed.")
        }
    }

    private func row(_ snapshot: SurveySnapshot) -> some View {
        let summary = SurveySnapshotSummary(project: snapshot.project)
        let deltas = SurveySnapshotSummary.deltas(
            snapshot: summary, current: survey.currentSnapshotSummary)
        return HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                Text(snapshot.name)
                    .font(Theme.Typography.cardTitle)
                Text(summary.line)
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text(snapshot.savedAt, style: .date)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                if !deltas.isEmpty {
                    Text(
                        String(
                            format: String(localized: "vs now: %@"),
                            deltas.joined(separator: " · "))
                    )
                    .font(.caption2)
                    .foregroundColor(AppPalette.info)
                }
            }
            Spacer()
            Button("Restore") { pendingRestore = snapshot }
            Button(role: .destructive) {
                pendingDelete = snapshot
            } label: {
                Image(systemName: "trash")
            }
            .buttonStyle(.borderless)
            .help("Delete variation")
            .accessibilityLabel("Delete variation")
        }
        .padding(DesignToken.Spacing.small)
        .appCardSurface()
    }
}
