import AppKit
import SwiftUI
import LanFiCore

/// The Rules tab: advisory rules, what they mark, and why there is no packet
/// filter behind them.
struct ConnectionRulesView: View {
    @ObservedObject var rules: ConnectionRulesModel
    @State private var editor: BlockRuleDraft?
    @State private var suggestions: [RuleTarget] = []
    @State private var isLoadingSuggestions = false
    @State private var notice: String?
    @State private var showingRemoveAllConfirm = false
    @State private var rulePendingDeletion: UUID?

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
            HStack {
                AppButton("Add rule", systemImage: "plus", tone: .primary) {
                    editor = BlockRuleDraft(scope: .application, value: "")
                }
                if !rules.rules.isEmpty {
                    Button("Remove all", role: .destructive) { showingRemoveAllConfirm = true }
                        .buttonStyle(.borderless)
                }
                Spacer()
                if let notice {
                    Text(notice)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Text(
                    rules.rules.isEmpty
                        ? String(localized: "No rules")
                        : String(localized: "\(rules.rules.count) rules")
                )
                .font(.caption)
                .foregroundColor(.secondary)
                fileMenu
            }

            if let lastError = rules.lastError {
                ToolkitErrorBanner(message: lastError)
            }

            AppCard {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                    HStack(spacing: DesignToken.Spacing.small) {
                        Label("Advisory rules", systemImage: RuleEnforcement.advisory.icon)
                            .font(Theme.Typography.cardTitle)
                        RuleEnforcementBadge(enforcement: RuleEnforcement.advisory)
                        Spacer(minLength: 0)
                    }
                    Text(verbatim: RuleEnforcement.advisory.summary)
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(verbatim: RuleEnforcement.advisory.detail)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if !suggestions.isEmpty {
                suggestionsCard
            }

            if rules.rules.isEmpty {
                ToolkitEmptyState(
                    icon: "shield.lefthalf.filled",
                    title: "No advisory rules",
                    message:
                        "Pick a running process or an installed application, or create one from any socket or process row."
                )
            } else {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                    ForEach(rules.rules) { rule in
                        AppCard {
                            HStack(spacing: DesignToken.Spacing.small) {
                                Toggle(
                                    "",
                                    isOn: Binding(
                                        get: { !rules.pendingRuleIDs.contains(rule.id) && rule.isEnabled },
                                        set: { newValue in
                                            if let error = rules.setEnabled(newValue, id: rule.id) {
                                                notice = error
                                            }
                                        })
                                )
                                .toggleStyle(.switch)
                                .controlSize(.mini)
                                .labelsHidden()
                                .help(rule.isEnabled ? "Disable this rule" : "Enable this rule")
                                .accessibilityLabel("Enabled")

                                Image(systemName: "shield.lefthalf.filled")
                                    .foregroundColor(
                                        rule.isEnabled
                                            ? AppPalette.warning : .secondary.opacity(0.6)
                                    )
                                    .help(rule.enforcement.summary)
                                VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                                    Text(rule.value)
                                        .font(.body.monospaced())
                                        .textSelection(.enabled)
                                    HStack(spacing: DesignToken.Spacing.tight) {
                                        Text(rule.scope.title)
                                            .font(.caption2)
                                            .foregroundColor(.secondary)
                                        if !rule.isEnabled {
                                            Text("Disabled")
                                                .font(DesignToken.Typography.badge)
                                                .foregroundColor(.secondary)
                                                .padding(.horizontal, DesignToken.Spacing.tight)
                                                .background(
                                                    DesignToken.Surface.controlFill, in: Capsule())
                                        }
                                    }
                                }
                                .opacity(rule.isEnabled ? 1 : 0.6)
                                Spacer()
                                Text(rule.createdAt.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                Button {
                                    editor = BlockRuleDraft(rule: rule)
                                } label: {
                                    Image(systemName: "pencil")
                                }
                                .buttonStyle(.borderless)
                                .help("Edit this rule")
                                .accessibilityLabel("Edit this rule")
                                Button(role: .destructive) {
                                    rulePendingDeletion = rule.id
                                } label: {
                                    Image(systemName: "trash")
                                }
                                .buttonStyle(.borderless)
                                .help("Delete this rule")
                                .accessibilityLabel("Delete this rule")
                            }
                            if rules.pendingRuleIDs.contains(rule.id) {
                                Text("Applying…")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                            if let error = rules.rowErrors[rule.id] {
                                Text(error)
                                    .font(.caption2)
                                    .foregroundColor(AppPalette.danger)
                                    .textSelection(.enabled)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
            }
        }
        .appContentPadding()
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .confirmationDialog(
            "Remove all advisory rules?",
            isPresented: $showingRemoveAllConfirm,
            titleVisibility: .visible
        ) {
            Button("Remove all", role: .destructive) {
                if let error = rules.removeAll() { notice = error }
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog(
            "Delete this rule?",
            isPresented: Binding(
                get: { rulePendingDeletion != nil },
                set: { if !$0 { rulePendingDeletion = nil } }),
            titleVisibility: .visible,
            presenting: rulePendingDeletion
        ) { id in
            Button("Delete", role: .destructive) {
                if let error = rules.remove(id: id) {
                    notice = error
                } else {
                    rulePendingDeletion = nil
                }
            }
            Button("Cancel", role: .cancel) { rulePendingDeletion = nil }
        } message: { _ in
            Text(
                "The rule will no longer be flagged by LanFi. It can be recreated from the active-connections list."
            )
        }
        .sheet(item: $editor) { draft in
            BlockRuleEditorSheet(draft: draft) { rule in
                let error: String?
                if draft.ruleID == nil {
                    error = rules.add(rule)
                } else {
                    error = rules.update(rule)
                }
                if let error { return error }
                notice = nil
                Task { await refreshSuggestions() }
                return nil
            }
        }
        .task {
            #if DEBUG
                if DemoData.isEnabled { return }
            #endif
            await refreshSuggestions()
        }
        .onChange(of: rules.rules) { _ in Task { await refreshSuggestions() } }
    }

    /// Apps that are talking right now and have no rule yet. One click turns a
    /// row into a rule, which is the whole point of a rules screen: you see
    /// what is active instead of recalling executable names.
    private var suggestionsCard: some View {
        AppCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack(spacing: DesignToken.Spacing.tight) {
                    Label("Active connections without a rule", systemImage: "bolt.horizontal")
                        .font(Theme.Typography.cardTitle)
                    if isLoadingSuggestions {
                        ProgressView().controlSize(.small)
                    }
                    Spacer()
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: DesignToken.Spacing.tight) {
                        ForEach(suggestions) { target in
                            Button {
                                if let error = rules.add(target.rule) {
                                    notice = error
                                } else {
                                    notice = ConnectionBlockRule.addedNotice(for: target.rule)
                                }
                            } label: {
                                HStack(spacing: DesignToken.Spacing.tight) {
                                    Image(systemName: "plus.circle")
                                        .font(.caption2.weight(.semibold))
                                    VStack(alignment: .leading, spacing: 0) {
                                        Text(target.name)
                                            .font(.caption.weight(.medium))
                                        Text(target.detail)
                                            .font(DesignToken.Typography.captionSmall)
                                            .foregroundColor(.secondary)
                                    }
                                }
                                .padding(.horizontal, DesignToken.Spacing.small)
                                .padding(.vertical, DesignToken.Spacing.tight)
                                .background(
                                    RoundedRectangle(cornerRadius: DesignToken.Radius.control)
                                        .fill(DesignToken.Surface.panel)
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: DesignToken.Radius.control)
                                        .stroke(
                                            DesignToken.Surface.border,
                                            lineWidth: DesignToken.Stroke.hairline)
                                )
                            }
                            .buttonStyle(.plain)
                            .help("Add a rule for \(target.name)")
                        }
                    }
                }
            }
        }
    }

    /// Moving a rule set to another machine, or keeping a copy before an
    /// experiment, is one JSON file in each direction.
    private var fileMenu: some View {
        Menu {
            Button(String(localized: "Export rules…"), systemImage: "square.and.arrow.up") {
                exportRules()
            }
            .disabled(rules.rules.isEmpty)
            Button(String(localized: "Import rules…"), systemImage: "square.and.arrow.down") {
                importRules()
            }
            Divider()
            Button(String(localized: "Export pf anchor…"), systemImage: "doc.plaintext") {
                exportPFAnchor()
            }
            .disabled(PFAnchorExporter.plan(for: rules.rules).isEmpty)
            .help(
                "pf can match hosts, ports and users, not applications. The file is loaded by you, not by LanFi."
            )
        } label: {
            AppIconMenuLabel(systemImage: "doc.badge.gearshape")
        }
        .appMenuStyle()
        .help("Rules file")
        .accessibilityLabel("Rules file")
    }

    private func exportRules() {
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "lanfi-block-rules.json"
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try rules.exportData().write(to: url, options: .atomic)
            notice = String(
                format: String(localized: "Exported %lld rules"), rules.rules.count)
        } catch {
            notice = String(localized: "Could not write the rules file.")
        }
    }

    /// pf has no application or PID match, so only host/port/user rules are
    /// written. The app never runs `pfctl`: the user reviews the anchor and
    /// loads it with administrator rights, exactly as macOS expects.
    private func exportPFAnchor() {
        let plan = PFAnchorExporter.plan(for: rules.rules)
        guard !plan.isEmpty else { return }
        let panel = NSSavePanel()
        panel.canCreateDirectories = true
        panel.nameFieldStringValue = "lanfi-pf-anchor.conf"
        panel.allowedContentTypes = [.plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            try plan.text.write(to: url, atomically: true, encoding: .utf8)
            notice = String(
                format: String(localized: "Exported %lld pf rules (%lld stay advisory)"),
                plan.lines.count, plan.unsupportedCount)
        } catch {
            notice = String(localized: "Could not write the pf anchor file.")
        }
    }

    private func importRules() {
        let panel = NSOpenPanel()
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false
        panel.allowedContentTypes = [.json]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let result = try rules.importData(Data(contentsOf: url))
            notice = String(
                format: String(localized: "Imported %lld rules (%lld updated)"),
                result.added, result.updated)
            Task { await refreshSuggestions() }
        } catch {
            notice = String(localized: "That file is not a LanFi rules file.")
        }
    }

    private func refreshSuggestions() async {
        isLoadingSuggestions = true
        defer { isLoadingSuggestions = false }
        guard let connections = try? await OpenConnectionsService.fetch(includeListeners: false)
        else {
            suggestions = []
            return
        }
        suggestions = RuleSuggestionBuilder.suggestions(
            connections: connections, rules: rules.rules)
    }
}

struct BlockRuleDraft: Identifiable {
    let id = UUID()
    /// Set when an existing rule is opened for editing. The sheet keeps the
    /// rule's id and creation date, so saving updates instead of duplicating.
    var ruleID: UUID?
    var createdAt: Date?
    var scope: BlockRuleScope
    var value: String
    var note: String?
    var isEnabled = true

    init(scope: BlockRuleScope, value: String, note: String? = nil) {
        self.scope = scope
        self.value = value
        self.note = note
    }

    init(rule: ConnectionBlockRule) {
        ruleID = rule.id
        createdAt = rule.createdAt
        scope = rule.scope
        value = rule.value
        note = rule.note
        isEnabled = rule.isEnabled
    }
}
