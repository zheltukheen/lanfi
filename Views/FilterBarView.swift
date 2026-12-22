import SwiftUI
import LanFiCore

/// Horizontal filter strip that lives in the main window's top row. It replaces
/// the old collapsible Filters sidebar: bands, signal threshold, sorting,
/// grouping, saved filter rules and per-value quick filters are all one row.
struct FilterBarView: View {
    @ObservedObject var viewModel: AnalyzerViewModel
    @State private var showCategoryFilters = false
    @State private var showCustomFilters = false

    private struct SortOption: Identifiable {
        let key: String
        let title: String
        var id: String { key }
    }

    /// Sort options follow the visible table columns in column order, minus the
    /// identity columns (see `ColumnId.isSortableOption`), so a new or renamed
    /// column shows up here without a second list to maintain.
    private var sortOptions: [SortOption] {
        viewModel.columnDefinitions
            .sorted { $0.order < $1.order }
            .filter { $0.isVisible }
            .compactMap { definition in
                // Field-backed columns sort through the decoded-field catalogue,
                // so any visible one is a valid sort key.
                if definition.id.hasPrefix("field:") {
                    return SortOption(key: definition.id, title: definition.displayTitle)
                }
                guard let column = ColumnId(rawValue: definition.id), column.isSortableOption
                else { return nil }
                return SortOption(key: definition.id, title: definition.displayTitle)
            }
    }

    private let signalPresets: [Double] = [-100, -90, -80, -70, -60, -50]

    var body: some View {
        VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
            ViewThatFits(in: .horizontal) {
                HStack(spacing: Theme.Spacing.small) {
                    primaryFilters
                    queryControls
                }
                VStack(alignment: .leading, spacing: Theme.Spacing.tight) {
                    primaryFilters
                    queryControls
                }
            }
            if let error = viewModel.filterQueryError {
                Label(queryErrorText(error), systemImage: "exclamationmark.circle.fill")
                    .font(.caption)
                    .foregroundColor(Theme.Palette.danger)
            }
        }
        .padding(.horizontal, DesignToken.Spacing.medium)
        .padding(.vertical, DesignToken.Spacing.small)
        .background(Material.bar)
        .overlay(
            Rectangle().frame(height: Theme.Stroke.hairline).foregroundColor(Color(nsColor: .separatorColor)),
            alignment: .bottom
        )
        .sheet(isPresented: $showCustomFilters) {
            CustomFiltersView(viewModel: viewModel)
        }
    }

    private var primaryFilters: some View {
        HStack(spacing: Theme.Spacing.micro) {
            bandChips.fixedSize()
            Divider().frame(height: Theme.Toolbar.height)
            signalMenu
            sortMenu
            groupMenu
            rulesMenu
        }
    }

    private var queryControls: some View {
        HStack(spacing: Theme.Spacing.small) {
            queryField
            categoriesButton
            Spacer(minLength: 0)
            Text("\(viewModel.networks.count)/\(viewModel.totalNetworkCount)")
                .font(.caption.monospacedDigit())
                .foregroundColor(.secondary)
                .fixedSize()
                .help("Visible networks / networks in the scan")
            clearButton
        }
    }

    private var bandChips: some View {
        HStack(spacing: DesignToken.Spacing.small) {
            BandFilterChip(title: "2.4", color: AppPalette.band(.band24), isOn: $viewModel.filterBand24)
            BandFilterChip(title: "5", color: AppPalette.band(.band5), isOn: $viewModel.filterBand5)
            BandFilterChip(title: "6", color: AppPalette.band(.band6), isOn: $viewModel.filterBand6)
            BandFilterChip(title: "Wi-Fi 7", color: AppPalette.ok, isOn: $viewModel.filterWiFi7)
            BandFilterChip(title: String(localized: "Other"), color: .gray, isOn: $viewModel.filterOther)
        }
    }

    private var signalMenu: some View {
        Menu {
            ForEach(signalPresets, id: \.self) { value in
                Button {
                    viewModel.minSignalThreshold = value
                } label: {
                    if viewModel.minSignalThreshold == value {
                        Label(signalTitle(value), systemImage: "checkmark")
                    } else {
                        Text(signalTitle(value))
                    }
                }
            }
        } label: {
            AppMenuLabel(
                title: signalTitle(viewModel.minSignalThreshold),
                systemImage: "cellularbars",
                isActive: viewModel.minSignalThreshold > -100)
        }
        .appMenuStyle()
        .help("Minimum signal")
    }

    private func signalTitle(_ value: Double) -> String {
        value <= -100 ? String(localized: "Any signal") : "≥ \(Int(value)) dBm"
    }

    private var sortMenu: some View {
        HStack(spacing: DesignToken.Spacing.hairline) {
            Menu {
                ForEach(sortOptions) { option in
                    Button {
                        viewModel.currentSortKey = option.key
                    } label: {
                        if viewModel.currentSortKey == option.key {
                            Label(option.title, systemImage: "checkmark")
                        } else {
                            Text(option.title)
                        }
                    }
                }
            } label: {
                AppMenuLabel(
                    title: sortTitle, systemImage: "arrow.up.arrow.down", isActive: true)
            }
            .appMenuStyle()

            Button {
                viewModel.isSortAscending.toggle()
            } label: {
                Image(systemName: viewModel.isSortAscending ? "arrow.up" : "arrow.down")
                    .font(.caption2.weight(.semibold))
            }
            .buttonStyle(.borderless)
            .help(viewModel.isSortAscending ? "Ascending" : "Descending")
            .accessibilityLabel(viewModel.isSortAscending ? "Sort ascending" : "Sort descending")
        }
    }

    private var sortTitle: String {
        if let key = viewModel.currentSortKey,
            let definition = viewModel.columnDefinitions.first(where: { $0.id == key })
        {
            return definition.displayTitle
        }
        return ColumnId.signal.defaultTitle
    }

    private var groupMenu: some View {
        Menu {
            ForEach(NetworkGroupMode.allCases) { mode in
                Button {
                    viewModel.groupMode = mode
                } label: {
                    if viewModel.groupMode == mode {
                        Label(LocalizedStringKey(mode.title), systemImage: "checkmark")
                    } else {
                        Text(LocalizedStringKey(mode.title))
                    }
                }
            }
        } label: {
            AppMenuLabel(
                title: viewModel.groupMode == .none ? String(localized: "No grouping") : viewModel.groupMode.title,
                systemImage: "square.grid.2x2",
                isActive: viewModel.groupMode != .none)
        }
        .appMenuStyle()
        .help("Group networks")
    }

    private var rulesMenu: some View {
        Menu {
            Button("None") { viewModel.setActiveFilter(nil) }
            Divider()
            ForEach(viewModel.allFilters) { filter in
                Button {
                    viewModel.setActiveFilter(filter)
                } label: {
                    if viewModel.activeFilterId == filter.id {
                        Label(filter.name, systemImage: "checkmark")
                    } else {
                        Text(filter.name)
                    }
                }
            }
            Divider()
            Button("Edit custom filters…") { showCustomFilters = true }
        } label: {
            AppMenuLabel(
                title: viewModel.activeFilter?.name ?? "No rule",
                systemImage: "line.3.horizontal.decrease.circle",
                isActive: viewModel.activeFilter != nil)
        }
        .appMenuStyle()
        .help("Saved filter rules")
    }

    /// A typed refinement next to the chips and the rule menu. A query the row
    /// editor can express is offered as a filter; a mixed `AND`/`OR` tree stays
    /// here, where the grammar can hold it.
    private var queryField: some View {
        HStack(spacing: DesignToken.Spacing.tight) {
            Image(systemName: "chevron.left.forwardslash.chevron.right")
                .font(DesignToken.Typography.captionSmall)
                .foregroundColor(.secondary)
            TextField("Filter query", text: $viewModel.filterQueryText)
                .textFieldStyle(.plain)
                .font(.caption.monospaced())
                .frame(minWidth: Theme.Layout.controlWidthSmall, idealWidth: Theme.Layout.controlWidthComfortable)
            if !viewModel.filterQueryText.isEmpty {
                Button {
                    viewModel.filterQueryText = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.borderless)
                .help("Clear search")
                .accessibilityLabel("Clear search")
            }
            if viewModel.filterQueryError == nil && !viewModel.filterQueryText.isEmpty {
                if viewModel.canSaveFilterQuery {
                    Button {
                        viewModel.saveFilterQueryAsFilter()
                    } label: {
                        Image(systemName: "plus.circle")
                    }
                    .buttonStyle(.borderless)
                    .help("Save query as a filter")
                    .accessibilityLabel("Save query as a filter")
                } else {
                    Image(systemName: "plus.circle")
                        .foregroundColor(DesignToken.Surface.inactive)
                        .help("Only a query with one connective can be saved as rows.")
                }
            }
        }
        .padding(.horizontal, DesignToken.Spacing.small)
        .frame(height: DesignToken.Toolbar.height)
        .background(
            DesignToken.Surface.controlFill,
            in: RoundedRectangle(cornerRadius: DesignToken.Radius.control)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignToken.Radius.control)
                .strokeBorder(
                    viewModel.filterQueryError == nil ? Color.clear : DesignToken.Palette.danger,
                    lineWidth: Theme.Stroke.hairline)
        )
        .help(
            "Type field:value conditions joined with AND/OR; parentheses group them. Example: band:5G AND rssi:>-60"
        )
    }

    private func queryErrorText(_ error: FilterQueryError) -> String {
        switch error {
        case .unknownField(let field, let position):
            return String(
                format: String(localized: "Unknown filter field “%@” at character %ld"), field,
                position + 1)
        case .missingValue(let field, let position):
            return String(
                format: String(localized: "Missing value for “%@” at character %ld"), field,
                position + 1)
        case .unexpectedToken(let token, let position):
            return String(
                format: String(localized: "Unexpected “%@” at character %ld"), token,
                position + 1)
        case .missingOperand(let position):
            return String(
                format: String(localized: "Expected a condition at character %ld"), position + 1)
        case .unbalancedParenthesis(let position):
            return String(
                format: String(localized: "Unbalanced parenthesis at character %ld"), position + 1)
        }
    }

    private var categoriesButton: some View {
        AppChip(
            title: String(localized: "Filters"),
            systemImage: "slider.horizontal.3",
            isOn: !viewModel.quickFilters.isEmpty,
            badge: viewModel.quickFilters.isEmpty ? nil : "\(viewModel.quickFilters.count)"
        ) {
            showCategoryFilters = true
        }
        .popover(isPresented: $showCategoryFilters, arrowEdge: .bottom) {
            categoryPopover
        }
        .help("Filter by channel, security, vendor and more")
    }

    private var categoryPopover: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                HStack {
                    Text("Quick Filters")
                        .font(.caption.bold())
                    Spacer()
                    Button("Manage…") { showCustomFilters = true }
                        .buttonStyle(.borderless)
                        .font(.caption2)
                }
                if viewModel.filterColumns.isEmpty {
                    Text("Enable more columns to filter by them.")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                } else {
                    ForEach(viewModel.filterColumns) { category in
                        FilterCategorySection(
                            column: category,
                            options: viewModel.sidebarOptions(for: category),
                            selection: Binding(
                                get: { viewModel.filterSelection(for: category) },
                                set: { viewModel.setFilterSelection($0, for: category) }
                            )
                        )
                    }
                }
            }
            .padding(DesignToken.Spacing.medium)
        }
        .frame(width: 320)
        .frame(maxHeight: 430)
        .background(Theme.Surface.window)
    }

    private var clearButton: some View {
        Button {
            viewModel.clearAllFilters()
        } label: {
            Image(systemName: "xmark.circle.fill")
                .foregroundColor(viewModel.hasActiveFilters ? .secondary : DesignToken.Surface.inactive)
        }
        .buttonStyle(.borderless)
        .disabled(!viewModel.hasActiveFilters)
        .help("Clear all filters")
        .accessibilityLabel("Clear all filters")
    }
}

private struct FilterCategorySection: View {
    let column: FilterColumn
    let options: [(value: String, count: Int)]
    @Binding var selection: Set<String>
    @State private var expanded = false

    var body: some View {
        AppDisclosureGroup(isExpanded: $expanded) {
            HStack(spacing: DesignToken.Spacing.micro) {
                Image(systemName: column.systemImage)
                    .font(.caption)
                    .foregroundColor(selection.isEmpty ? .secondary : .accentColor)
                    .frame(width: 15)
                Text(column.title)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                Spacer()
                if !selection.isEmpty {
                    Text("\(selection.count)")
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.accentColor)
                }
            }
            .padding(.vertical, DesignToken.Spacing.tight)
        } content: {
            VStack(spacing: DesignToken.Spacing.hairline) {
                row("All", count: nil, isSelected: selection.isEmpty) {
                    selection.removeAll()
                }
                ForEach(options, id: \.value) { option in
                    row(option.value, count: option.count, isSelected: selection.contains(option.value)) {
                        if selection.contains(option.value) {
                            selection.remove(option.value)
                        } else {
                            selection.insert(option.value)
                        }
                    }
                }
            }
            .padding(.leading, DesignToken.Spacing.tight)
        }
    }

    private func row(
        _ label: String,
        count: Int?,
        isSelected: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: DesignToken.Spacing.tight) {
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(DesignToken.Typography.captionSmall)
                    .foregroundColor(isSelected ? .accentColor : DesignToken.Surface.inactive)
                    .frame(width: 11)
                Text(label)
                    .font(.caption)
                    .lineLimit(1)
                Spacer()
                if let count {
                    Text("\(count)")
                        .font(.caption2.monospacedDigit())
                        .foregroundColor(.secondary)
                }
            }
            .padding(.vertical, DesignToken.Spacing.tight)
            .padding(.horizontal, DesignToken.Spacing.tight)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: DesignToken.Radius.badge)
                    .fill(isSelected ? DesignToken.Surface.selectionFill : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
