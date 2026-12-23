import SwiftUI

struct CustomFiltersView: View {
    @ObservedObject var viewModel: AnalyzerViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var selectedId: String?
    @State private var draft: CustomFilter?
    @State private var showingDeleteConfirm = false
    @State private var showingClearActiveConfirm = false

    private var filters: [CustomFilter] { viewModel.allFilters }
    private var selected: CustomFilter? {
        guard let selectedId else { return nil }
        return filters.first { $0.id == selectedId }
    }

    var body: some View {
        VStack(spacing: 0) {
            AppSheetHeader(
                icon: "line.3.horizontal.decrease.circle",
                title: "Custom filters",
                subtitle: "Combine field conditions with all/any logic, or apply automatic rules."
            ) {
                AppButton("Close", tone: .secondary) { dismiss() }
            }
            .padding(.bottom, DesignToken.Spacing.compact)
            Divider()

            HStack(spacing: 0) {
                sidebar.frame(width: 220)
                Divider()
                editor.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .appSheet(width: DesignToken.Layout.sheetWidthWide, minHeight: 540)
        .onAppear {
            if selectedId == nil { selectedId = viewModel.activeFilterId ?? filters.first?.id }
            draft = selected
        }
        .onChange(of: selectedId) { _ in
            draft = selected.map { filter in
                var copy = filter
                copy.id = filter.isBuiltIn ? UUID().uuidString : filter.id
                return copy
            }
        }
        .confirmationDialog(
            "Delete this filter?",
            isPresented: $showingDeleteConfirm,
            titleVisibility: .visible,
            presenting: selected
        ) { filter in
            Button("Delete", role: .destructive) {
                viewModel.deleteCustomFilter(filter)
                selectedId = nil
                draft = nil
            }
            Button("Cancel", role: .cancel) {}
        } message: { filter in
            Text(
                String(
                    format: String(localized: "%@ and its conditions will be removed."),
                    filter.name))
        }
        .confirmationDialog(
            "Clear the active rule?",
            isPresented: $showingClearActiveConfirm,
            titleVisibility: .visible
        ) {
            Button("Clear active rule", role: .destructive) {
                viewModel.setActiveFilter(nil)
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("No automatic filter will run until you apply one again.")
        }
    }

    private var sidebar: some View {
        VStack(spacing: 0) {
            List(selection: $selectedId) {
                Section("Automatic") {
                    ForEach(filters.filter(\.isBuiltIn)) { filter in
                        Label(filter.name, systemImage: "bolt")
                            .tag(filter.id as String?)
                    }
                }
                Section("My filters") {
                    ForEach(filters.filter { !$0.isBuiltIn }) { filter in
                        Label(filter.name, systemImage: "line.3.horizontal.decrease.circle")
                            .tag(filter.id as String?)
                    }
                }
            }
            .listStyle(.sidebar)
            Divider()
            HStack {
                Button {
                    let newFilter = CustomFilter(
                        id: UUID().uuidString, name: "New filter", matchAll: true,
                        rules: [
                            NetworkFilterRule(field: .signal, op: .lessThan, value: "-75")
                        ])
                    viewModel.saveCustomFilter(newFilter)
                    selectedId = newFilter.id
                    draft = newFilter
                } label: {
                    Image(systemName: "plus")
                }
                .help("New filter")
                .accessibilityLabel("New filter")
                Spacer()
                if let selected, !selected.isBuiltIn {
                    Button(role: .destructive) {
                        showingDeleteConfirm = true
                    } label: {
                        Image(systemName: "trash")
                    }
                    .help("Delete filter")
                    .accessibilityLabel("Delete filter")
                }
            }
            .buttonStyle(.borderless)
            .padding(DesignToken.Spacing.small)
        }
    }

    @ViewBuilder
    private var editor: some View {
        if let filter = selected, let _ = draft {
            ScrollView {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
                    HStack {
                        Text(filter.name).font(Theme.Typography.cardTitle)
                        if filter.isBuiltIn {
                            Text("AUTOMATIC")
                                .font(DesignToken.Typography.micro)
                                .padding(.horizontal, DesignToken.Spacing.tight)
                                .padding(.vertical, DesignToken.Spacing.hairline)
                                .background(DesignToken.Surface.selectionFill)
                                .clipShape(Capsule())
                        }
                        Spacer()
                    }

                    if filter.isBuiltIn {
                        Text("This rule is built in and cannot be edited.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        ruleList(filter.rules, editable: false)
                    } else {
                        TextField("Filter name", text: binding(\.name))
                            .textFieldStyle(.roundedBorder)
                        Toggle("Match all rules (AND)", isOn: binding(\.matchAll))
                            .toggleStyle(.switch)
                        ruleList(draft?.rules ?? [], editable: true)
                        Button {
                            var rules = draft?.rules ?? []
                            rules.append(NetworkFilterRule(field: .ssid, op: .contains, value: ""))
                            draft?.rules = rules
                        } label: {
                            Label("Add condition", systemImage: "plus")
                        }
                        .controlSize(.small)
                    }

                    HStack {
                        AppButton("Apply", tone: .primary) {
                            viewModel.setActiveFilter(filter)
                            dismiss()
                        }
                        if filter.isBuiltIn == false {
                            AppButton("Save", tone: .secondary) {
                                if let draft { viewModel.saveCustomFilter(draft) }
                            }
                        }
                        AppButton(
                            "Clear active rule", tone: .secondary,
                            isEnabled: viewModel.activeFilterId != nil
                        ) {
                            showingClearActiveConfirm = true
                        }
                        Spacer()
                        if viewModel.activeFilterId == filter.id {
                            Label("Active", systemImage: "checkmark.circle.fill")
                                .font(.caption)
                                .foregroundColor(AppPalette.ok)
                        }
                    }
                }
                .padding(DesignToken.Spacing.large)
            }
        } else {
            VStack(spacing: DesignToken.Spacing.small) {
                Image(systemName: "line.3.horizontal.decrease.circle")
                    .font(Theme.Typography.emptyStateIcon)
                    .foregroundColor(Theme.Surface.emptyStateGlyph)
                Text("Select or create a filter").font(Theme.Typography.cardTitle)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ViewBuilder
    private func ruleList(_ rules: [NetworkFilterRule], editable: Bool) -> some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.micro) {
            ForEach(rules) { rule in
                HStack(spacing: DesignToken.Spacing.micro) {
                    if editable {
                        Picker("", selection: fieldBinding(rule.id)) {
                            ForEach(NetworkFilterField.allCases) { Text($0.title).tag($0) }
                        }
                        .labelsHidden()
                        .frame(width: 135)
                        Picker("", selection: opBinding(rule.id)) {
                            ForEach(NetworkFilterOperator.allCases) { Text($0.title).tag($0) }
                        }
                        .labelsHidden()
                        .frame(width: DesignToken.Layout.controlWidthMedium)
                        TextField("Value", text: valueBinding(rule.id))
                            .textFieldStyle(.roundedBorder)
                        Button(role: .destructive) {
                            draft?.rules.removeAll { $0.id == rule.id }
                        } label: {
                            Image(systemName: "minus.circle")
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("Remove condition")
                    } else {
                        Text(rule.field.title).font(.caption.bold())
                        Text(rule.op.title).font(.caption).foregroundColor(.secondary)
                        Text(rule.value).font(.caption.monospaced())
                        Spacer()
                    }
                }
                .padding(DesignToken.Spacing.small)
                .background(Theme.Surface.panel)
                .clipShape(RoundedRectangle(cornerRadius: DesignToken.Radius.control))
            }
        }
    }

    private func binding<T>(_ keyPath: WritableKeyPath<CustomFilter, T>) -> Binding<T> {
        Binding(
            get: { draft?[keyPath: keyPath] ?? selected![keyPath: keyPath] },
            set: { draft?[keyPath: keyPath] = $0 }
        )
    }

    private func fieldBinding(_ id: UUID) -> Binding<NetworkFilterField> {
        Binding(
            get: { draft?.rules.first { $0.id == id }?.field ?? .ssid },
            set: { value in
                if let index = draft?.rules.firstIndex(where: { $0.id == id }) { draft?.rules[index].field = value }
            }
        )
    }

    private func opBinding(_ id: UUID) -> Binding<NetworkFilterOperator> {
        Binding(
            get: { draft?.rules.first { $0.id == id }?.op ?? .equals },
            set: { value in
                if let index = draft?.rules.firstIndex(where: { $0.id == id }) { draft?.rules[index].op = value }
            }
        )
    }

    private func valueBinding(_ id: UUID) -> Binding<String> {
        Binding(
            get: { draft?.rules.first { $0.id == id }?.value ?? "" },
            set: { value in
                if let index = draft?.rules.firstIndex(where: { $0.id == id }) { draft?.rules[index].value = value }
            }
        )
    }
}
