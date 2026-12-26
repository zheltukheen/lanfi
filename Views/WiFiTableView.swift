//
//  WiFiTableView.swift
//

import LanFiCore
import SwiftUI
import AppKit

extension NSUserInterfaceItemIdentifier {
    static let bssid = NSUserInterfaceItemIdentifier("bssid")
}

struct WiFiTableView: NSViewRepresentable {
    @ObservedObject var viewModel: AnalyzerViewModel
    /// Persisted row height in points; @AppStorage keeps the AppKit table in
    /// sync when the density picker changes.
    @AppStorage(AppSettingsKey.rowDensity.rawValue) private var rowDensity: Double = 30

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        let tableView = NSTableView()

        scrollView.scrollerStyle = .overlay
        scrollView.autohidesScrollers = true

        tableView.delegate = context.coordinator
        tableView.dataSource = context.coordinator

        // 3. УБИРАЕМ РАЗДЕЛИТЕЛИ
        tableView.columnAutoresizingStyle = .noColumnAutoresizing
        tableView.allowsColumnReordering = true
        tableView.allowsColumnResizing = true

        // Включаем чередование цветов
        tableView.usesAlternatingRowBackgroundColors = true

        // Убираем сетку (вертикальные и горизонтальные линии)
        tableView.gridStyleMask = []

        // A little more breathing room per row; keeps the table compact but readable.
        tableView.rowHeight = TableDensity.resolve(rowHeight: rowDensity).rowHeight
        tableView.intercellSpacing = NSSize(width: 0, height: 2)

        tableView.headerView = NSTableHeaderView()

        // Контекстные меню
        let headerMenu = NSMenu()
        headerMenu.delegate = context.coordinator
        tableView.headerView?.menu = headerMenu

        tableView.allowsEmptySelection = true
        tableView.allowsMultipleSelection = true
        tableView.setAccessibilityLabel("Wi-Fi networks")

        let rowMenu = NSMenu()
        rowMenu.delegate = context.coordinator
        context.coordinator.rowMenu = rowMenu
        tableView.menu = rowMenu

        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true

        context.coordinator.tableView = tableView

        NotificationCenter.default.addObserver(
            context.coordinator,
            selector: #selector(Coordinator.columnDidMove(_:)),
            name: NSTableView.columnDidMoveNotification,
            object: tableView
        )
        NotificationCenter.default.addObserver(
            context.coordinator,
            selector: #selector(Coordinator.columnDidResize(_:)),
            name: NSTableView.columnDidResizeNotification,
            object: tableView
        )

        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        guard let tableView = nsView.documentView as? NSTableView else { return }

        let targetDefinitions = viewModel.columnDefinitions.sorted {
            if $0.isPinned != $1.isPinned { return $0.isPinned && !$1.isPinned }
            return $0.order < $1.order
        }
        let targetVisibleDefinitions = targetDefinitions.filter { $0.isVisible }

        // D3: the density picker drives the AppKit row height and cell font.
        let density = TableDensity.resolve(rowHeight: rowDensity)
        if abs(tableView.rowHeight - density.rowHeight) > 0.5 {
            tableView.rowHeight = density.rowHeight
            tableView.reloadData()
        }

        context.coordinator.isProgrammaticUpdate = true

        let currentColumnIdentifiers = Set(tableView.tableColumns.map { $0.identifier.rawValue })
        let targetIdentifiers = Set(targetVisibleDefinitions.map { $0.id })

        // Remove
        let toRemove = currentColumnIdentifiers.subtracting(targetIdentifiers)
        for id in toRemove {
            if let col = tableView.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier(id)) {
                tableView.removeTableColumn(col)
            }
        }

        // Add/Update
        for def in targetVisibleDefinitions {
            let id = NSUserInterfaceItemIdentifier(def.id)
            let column: NSTableColumn

            if let existing = tableView.tableColumn(withIdentifier: id) {
                column = existing
            } else {
                column = NSTableColumn(identifier: id)
                column.minWidth = 50
                tableView.addTableColumn(column)
            }

            let columnId = ColumnId(rawValue: def.id)
            let headerText = TableHeaderDecoration.title(
                base: def.displayTitle,
                isGrouped: viewModel.groupMode != .none
                    && def.id == targetVisibleDefinitions.first?.id)
            if column.title != def.displayTitle { column.title = def.displayTitle }
            column.headerToolTip = columnId?.headerTip
            // Never fight the user while a header divider is being dragged.
            if !context.coordinator.isUserResizingColumn,
                abs(column.width - def.width) > 1.0
            {
                column.width = def.width
            }
            if let headerCell = column.headerCell as? PaddedHeaderCell {
                if headerCell.stringValue != headerText { headerCell.stringValue = headerText }
                if headerCell.alignment != def.alignment.nsTextAlignment {
                    headerCell.alignment = def.alignment.nsTextAlignment
                }
                headerCell.lineBreakMode = .byTruncatingTail
            } else {
                let headerCell = PaddedHeaderCell(textCell: headerText)
                headerCell.alignment = def.alignment.nsTextAlignment
                headerCell.lineBreakMode = .byTruncatingTail
                column.headerCell = headerCell
            }

            if column.sortDescriptorPrototype?.key != def.id {
                column.sortDescriptorPrototype = NSSortDescriptor(key: def.id, ascending: true)
            }
        }

        // Reorder
        for (targetIndex, def) in targetVisibleDefinitions.enumerated() {
            let id = NSUserInterfaceItemIdentifier(def.id)
            if let currentIndex = tableView.tableColumns.firstIndex(where: { $0.identifier == id }) {
                if currentIndex != targetIndex {
                    tableView.moveColumn(currentIndex, toColumn: targetIndex)
                }
            }
        }

        context.coordinator.isProgrammaticUpdate = false

        if let sortKey = viewModel.currentSortKey {
            let descriptor = NSSortDescriptor(key: sortKey, ascending: viewModel.isSortAscending)
            if tableView.sortDescriptors.first != descriptor {
                tableView.sortDescriptors = [descriptor]
            }
        }

        context.coordinator.reloadIfNeeded(
            tableView,
            rowIDs: viewModel.tableRows.map(\.id),
            columnIDs: targetVisibleDefinitions.map(\.id))
        restoreSelection(in: tableView, coordinator: context.coordinator)
    }

    private func restoreSelection(in tableView: NSTableView, coordinator: Coordinator) {
        let ids = viewModel.selectedNetworkIds
        guard !ids.isEmpty else {
            if tableView.selectedRow >= 0 {
                coordinator.isUpdatingSelection = true
                tableView.deselectAll(nil)
                coordinator.isUpdatingSelection = false
            }
            return
        }

        let indexes = IndexSet(
            viewModel.tableRows.enumerated().compactMap { index, row in
                guard let network = row.network, ids.contains(network.id) else { return nil }
                return index
            }
        )
        guard !indexes.isEmpty else {
            if tableView.selectedRow >= 0 {
                coordinator.isUpdatingSelection = true
                tableView.deselectAll(nil)
                coordinator.isUpdatingSelection = false
            }
            return
        }
        if tableView.selectedRowIndexes != indexes {
            coordinator.isUpdatingSelection = true
            tableView.selectRowIndexes(indexes, byExtendingSelection: false)
            if let first = indexes.first { tableView.scrollRowToVisible(first) }
            coordinator.isUpdatingSelection = false
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    @MainActor
    class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate, NSMenuDelegate {
        var parent: WiFiTableView
        weak var tableView: NSTableView?
        var rowMenu: NSMenu?

        var isProgrammaticUpdate = false
        var isUpdatingSelection = false
        var isUserResizingColumn = false
        var isAutoSizingColumns = false
        private var lastRowIDs: [String] = []
        private var lastColumnIDs: [String] = []

        private var pendingColumnWidths: [String: CGFloat] = [:]
        private var widthPersistWorkItem: DispatchWorkItem?

        private static let dateFormatter: DateFormatter = {
            let f = DateFormatter(); f.dateStyle = .short; f.timeStyle = .medium; return f
        }()

        init(_ parent: WiFiTableView) {
            self.parent = parent
        }

        func numberOfRows(in tableView: NSTableView) -> Int {
            parent.viewModel.tableRows.count
        }

        /// Only reload the visible cells when the row/column structure did not
        /// change. A full reload is still used for filter, sort and column
        /// changes, where row identity or order changes.
        func reloadIfNeeded(
            _ tableView: NSTableView, rowIDs: [String], columnIDs: [String]
        ) {
            let structureChanged = rowIDs != lastRowIDs || columnIDs != lastColumnIDs
            lastRowIDs = rowIDs
            lastColumnIDs = columnIDs

            guard !structureChanged else {
                tableView.reloadData()
                return
            }
            let visibleRange = tableView.rows(in: tableView.visibleRect)
            guard visibleRange.length > 0, tableView.numberOfColumns > 0 else { return }
            let visibleRows = IndexSet(
                integersIn: visibleRange.location..<(visibleRange.location + visibleRange.length))
            tableView.reloadData(
                forRowIndexes: visibleRows,
                columnIndexes: IndexSet(integersIn: 0..<tableView.numberOfColumns))
        }

        func tableView(_ tableView: NSTableView, isGroupRow row: Int) -> Bool {
            guard row >= 0, row < parent.viewModel.tableRows.count else { return false }
            if case .group = parent.viewModel.tableRows[row] { return true }
            return false
        }

        func tableView(_ tableView: NSTableView, shouldSelectRow row: Int) -> Bool {
            guard row >= 0, row < parent.viewModel.tableRows.count else { return false }
            if case .group = parent.viewModel.tableRows[row] { return false }
            return true
        }

        func tableView(_ tableView: NSTableView, rowViewForRow row: Int) -> NSTableRowView? {
            guard row >= 0, row < parent.viewModel.tableRows.count,
                let network = parent.viewModel.tableRows[row].network
            else { return nil }
            let view = TintedRowView()
            view.tint = parent.viewModel.rowColor(for: network)
            return view
        }

        func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
            guard row >= 0, row < parent.viewModel.tableRows.count else { return tableView.rowHeight }
            if case .group = parent.viewModel.tableRows[row] { return 28 }
            return tableView.rowHeight
        }

        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            guard row >= 0, row < parent.viewModel.tableRows.count else { return nil }

            if case .group(let group) = parent.viewModel.tableRows[row] {
                if let column = tableColumn, column != tableView.tableColumns.first {
                    return nil
                }
                let cell =
                    tableView.makeView(withIdentifier: GroupTableCellView.identifier, owner: self)
                    as? GroupTableCellView
                    ?? {
                        let view = GroupTableCellView()
                        view.identifier = GroupTableCellView.identifier
                        return view
                    }()
                cell.configure(group: group)
                return cell
            }

            guard let column = tableColumn,
                let network = parent.viewModel.tableRows[row].network
            else { return nil }

            let colId = column.identifier.rawValue

            var cellView =
                tableView.makeView(withIdentifier: WiFiTableCellView.identifier, owner: self) as? WiFiTableCellView

            if cellView == nil {
                cellView = WiFiTableCellView()
                cellView?.identifier = WiFiTableCellView.identifier
            }

            let text = parent.viewModel.textForColumn(id: colId, net: network)
            let isConnected = (network.bssid == parent.viewModel.currentConnectedBSSID)
            let alignment =
                parent.viewModel.columnDefinitions.first(where: { $0.id == colId })?.alignment.nsTextAlignment ?? .left
            let visual = ColumnId(rawValue: colId).flatMap { column in
                TableMicroVisualFactory.visual(
                    for: column, network: network,
                    qualityScore: parent.viewModel.metrics(for: network)?.qualityScore)
            }
            let density = TableDensity.resolve(rowHeight: parent.rowDensity)

            cellView?.configure(
                text: text,
                isConnected: isConnected,
                alignment: alignment,
                highlightConnected: parent.viewModel.highlightConnectedNetworks,
                vendor: colId == ColumnId.vendor.rawValue ? network.vendor : nil,
                visual: visual,
                columnWidth: column.width,
                fontSize: density.fontSize
            )
            return cellView
        }

        func tableViewSelectionDidChange(_ notification: Notification) {
            guard !isUpdatingSelection, let tableView = notification.object as? NSTableView else { return }
            let ids = Set(
                tableView.selectedRowIndexes.compactMap { index -> String? in
                    guard index >= 0, index < parent.viewModel.tableRows.count else { return nil }
                    return parent.viewModel.tableRows[index].network?.id
                }
            )
            let primaryIndex = tableView.clickedRow >= 0 ? tableView.clickedRow : tableView.selectedRow
            let primary =
                primaryIndex >= 0 && primaryIndex < parent.viewModel.tableRows.count
                ? parent.viewModel.tableRows[primaryIndex].network?.id
                : nil

            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.parent.viewModel.setSelection(ids: ids, primary: primary)
            }
        }

        func tableView(_ tableView: NSTableView, sortDescriptorsDidChange oldDescriptors: [NSSortDescriptor]) {
            guard let sd = tableView.sortDescriptors.first, let key = sd.key else { return }
            parent.viewModel.sort(by: key, ascending: sd.ascending)
        }

        @objc func columnDidMove(_ notification: Notification) {
            guard !isProgrammaticUpdate, let tableView = notification.object as? NSTableView else { return }
            let newOrderMap = tableView.tableColumns.enumerated().map { (offset, col) in
                (id: col.identifier.rawValue, index: offset)
            }
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                for item in newOrderMap {
                    if let idx = self.parent.viewModel.columnDefinitions.firstIndex(where: { $0.id == item.id }) {
                        self.parent.viewModel.columnDefinitions[idx].order = item.index
                    }
                }
                self.parent.viewModel.saveColumnSettings()
            }
        }

        @objc func columnDidResize(_ notification: Notification) {
            guard !isProgrammaticUpdate,
                !isAutoSizingColumns,
                let col = notification.userInfo?["NSTableColumn"] as? NSTableColumn
            else { return }

            let id = col.identifier.rawValue
            let width = col.width

            // Ignore the echo of a programmatic width assignment.
            if let current = parent.viewModel.columnDefinitions.first(where: { $0.id == id }),
                abs(current.width - width) < 0.5
            {
                return
            }

            isUserResizingColumn = true
            pendingColumnWidths[id] = width
            widthPersistWorkItem?.cancel()

            let work = DispatchWorkItem { [weak self] in
                self?.commitPendingColumnWidths()
            }
            widthPersistWorkItem = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
        }

        private func commitPendingColumnWidths() {
            defer {
                pendingColumnWidths.removeAll()
                isUserResizingColumn = false
            }
            guard !pendingColumnWidths.isEmpty else { return }

            for (id, width) in pendingColumnWidths {
                if let index = parent.viewModel.columnDefinitions.firstIndex(where: { $0.id == id }) {
                    parent.viewModel.columnDefinitions[index].width = width
                }
            }
            parent.viewModel.saveColumnSettings()
        }

        func menuNeedsUpdate(_ menu: NSMenu) {
            if menu === rowMenu {
                buildRowMenu(menu)
                return
            }
            menu.removeAllItems()
            let clickedId = currentClickedColumnId()
            let clickedDef = clickedId.flatMap { id in
                parent.viewModel.columnDefinitions.first(where: { $0.id == id })
            }

            let autoSizeItem = NSMenuItem(
                title: "Auto Size Column", action: #selector(autoSizeColumn(_:)), keyEquivalent: "")
            autoSizeItem.target = self
            autoSizeItem.isEnabled = clickedId != nil
            autoSizeItem.representedObject = clickedId
            menu.addItem(autoSizeItem)

            let autoSizeAllItem = NSMenuItem(
                title: "Auto Size All Columns", action: #selector(autoSizeAllColumns(_:)), keyEquivalent: "")
            autoSizeAllItem.target = self
            menu.addItem(autoSizeAllItem)

            menu.addItem(NSMenuItem.separator())

            let highlightItem = NSMenuItem(
                title: "Highlight Connected Network", action: #selector(toggleHighlightConnected(_:)), keyEquivalent: ""
            )
            highlightItem.target = self
            highlightItem.state = parent.viewModel.highlightConnectedNetworks ? .on : .off
            menu.addItem(highlightItem)

            let alignMenu = NSMenuItem(title: "Align Text", action: nil, keyEquivalent: "")
            let alignSubmenu = NSMenu()
            let alignments: [(String, ColumnAlignment)] = [("Left", .left), ("Center", .center), ("Right", .right)]
            for (title, alignment) in alignments {
                let item = NSMenuItem(title: title, action: #selector(setAllColumnsAlignment(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = alignment.rawValue
                let allAlignments = parent.viewModel.columnDefinitions.map { $0.alignment }
                let uniqueAlignments = Set(allAlignments)
                if uniqueAlignments.count == 1, uniqueAlignments.first == alignment {
                    item.state = .on
                } else if uniqueAlignments.count > 1 {
                    item.state = .mixed
                } else {
                    item.state = .off
                }
                alignSubmenu.addItem(item)
            }
            alignMenu.submenu = alignSubmenu
            menu.addItem(alignMenu)

            menu.addItem(NSMenuItem.separator())

            let pinItem = NSMenuItem(title: "Pin Column", action: #selector(togglePinColumn(_:)), keyEquivalent: "")
            pinItem.target = self
            pinItem.isEnabled = clickedId != nil
            pinItem.representedObject = clickedId
            pinItem.state = (clickedDef?.isPinned == true) ? .on : .off
            menu.addItem(pinItem)

            menu.addItem(NSMenuItem.separator())

            let hideItem = NSMenuItem(title: "Hide Column", action: #selector(hideColumn(_:)), keyEquivalent: "")
            hideItem.target = self
            hideItem.isEnabled = clickedId != nil
            hideItem.representedObject = clickedId
            menu.addItem(hideItem)

            let renameItem = NSMenuItem(title: "Rename Column", action: #selector(renameColumn(_:)), keyEquivalent: "")
            renameItem.target = self
            renameItem.isEnabled = clickedId != nil
            renameItem.representedObject = clickedId
            menu.addItem(renameItem)

            menu.addItem(NSMenuItem.separator())

            let titleItem = NSMenuItem(title: "Columns", action: nil, keyEquivalent: "")
            titleItem.isEnabled = false
            menu.addItem(titleItem)

            let definitions = parent.viewModel.columnDefinitions.sorted { $0.displayTitle < $1.displayTitle }
            for def in definitions {
                let item = NSMenuItem(
                    title: def.displayTitle, action: #selector(toggleColumnFromMenu(_:)), keyEquivalent: "")
                item.target = self
                item.representedObject = def.id
                item.state = def.isVisible ? .on : .off
                menu.addItem(item)
            }
            menu.addItem(NSMenuItem.separator())
            let resetItem = NSMenuItem(title: "Reset Columns", action: #selector(resetColumns), keyEquivalent: "")
            resetItem.target = self
            menu.addItem(resetItem)
        }

        @objc func toggleColumnFromMenu(_ sender: NSMenuItem) {
            guard let colId = sender.representedObject as? String else { return }
            parent.viewModel.toggleColumn(colId)
        }

        @objc func resetColumns() {
            parent.viewModel.resetColumnsToDefault()
        }

        @objc func autoSizeColumn(_ sender: NSMenuItem) {
            guard let id = sender.representedObject as? String else { return }
            autoSizeColumns(ids: [id])
        }

        @objc func autoSizeAllColumns(_ sender: NSMenuItem) {
            let ids = parent.viewModel.columnDefinitions.filter { $0.isVisible }.map { $0.id }
            autoSizeColumns(ids: ids)
        }

        private func autoSizeColumns(ids: [String]) {
            guard let tableView = tableView else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.isAutoSizingColumns = true
                for id in ids {
                    guard let column = tableView.tableColumn(withIdentifier: NSUserInterfaceItemIdentifier(id)) else {
                        continue
                    }
                    let width = self.calculateBestWidth(for: id, header: column.title)
                    column.width = width
                    if let idx = self.parent.viewModel.columnDefinitions.firstIndex(where: { $0.id == id }) {
                        self.parent.viewModel.columnDefinitions[idx].width = width
                    }
                }
                self.isAutoSizingColumns = false
                self.parent.viewModel.saveColumnSettings()
                self.parent.viewModel.objectWillChange.send()
            }
        }

        private func calculateBestWidth(for id: String, header: String) -> CGFloat {
            let font = NSFont.systemFont(ofSize: NSFont.systemFontSize)
            let boldFont = NSFont.boldSystemFont(ofSize: NSFont.systemFontSize)
            var maxWidth = (header as NSString).size(withAttributes: [.font: boldFont]).width
            for net in parent.viewModel.networks {
                let text = parent.viewModel.textForColumn(id: id, net: net)
                let width = (text as NSString).size(withAttributes: [.font: font]).width
                if width > maxWidth { maxWidth = width }
            }
            return min(maxWidth + 16, 500)
        }

        @objc func toggleHighlightConnected(_ sender: NSMenuItem) {
            parent.viewModel.highlightConnectedNetworks.toggle()
            sender.state = parent.viewModel.highlightConnectedNetworks ? .on : .off
        }

        @objc func setAllColumnsAlignment(_ sender: NSMenuItem) {
            guard
                let rawAlignment = sender.representedObject as? Int,
                let alignment = ColumnAlignment(rawValue: rawAlignment)
            else { return }

            for idx in parent.viewModel.columnDefinitions.indices {
                parent.viewModel.columnDefinitions[idx].alignment = alignment
            }
            parent.viewModel.saveColumnSettings()
            parent.viewModel.objectWillChange.send()
            tableView?.reloadData()
        }

        @objc func togglePinColumn(_ sender: NSMenuItem) {
            guard let id = sender.representedObject as? String else { return }
            if let idx = parent.viewModel.columnDefinitions.firstIndex(where: { $0.id == id }) {
                parent.viewModel.columnDefinitions[idx].isPinned.toggle()
                parent.viewModel.saveColumnSettings()
                parent.viewModel.objectWillChange.send()
            }
        }

        @objc func hideColumn(_ sender: NSMenuItem) {
            guard let id = sender.representedObject as? String else { return }
            if let idx = parent.viewModel.columnDefinitions.firstIndex(where: { $0.id == id }) {
                parent.viewModel.columnDefinitions[idx].isVisible = false
                parent.viewModel.saveColumnSettings()
                parent.viewModel.objectWillChange.send()
            }
        }

        @objc func renameColumn(_ sender: NSMenuItem) {
            guard let id = sender.representedObject as? String,
                let initial = parent.viewModel.columnDefinitions.first(where: { $0.id == id })
            else { return }
            let current = initial.customTitle ?? initial.title

            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                let alert = NSAlert()
                alert.messageText = String(localized: "Rename Column")
                alert.informativeText = String(localized: "Enter a new column name:")
                let input = NSTextField(string: current)
                input.frame = NSRect(x: 0, y: 0, width: 240, height: 22)
                alert.accessoryView = input
                alert.addButton(withTitle: String(localized: "OK"))
                alert.addButton(withTitle: String(localized: "Cancel"))

                if alert.runModal() == .alertFirstButtonReturn {
                    let text = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard let index = self.parent.viewModel.columnDefinitions.firstIndex(where: { $0.id == id }) else {
                        return
                    }
                    self.parent.viewModel.columnDefinitions[index].customTitle = text.isEmpty ? nil : text
                    self.parent.viewModel.saveColumnSettings()
                    self.parent.viewModel.objectWillChange.send()
                }
            }
        }

        private func currentClickedColumnId() -> String? {
            guard let tableView = tableView else { return nil }
            var index = tableView.clickedColumn
            if index < 0, let headerView = tableView.headerView, let event = NSApp.currentEvent {
                let locationInHeader = headerView.convert(event.locationInWindow, from: nil)
                index = headerView.column(at: locationInHeader)
            }
            guard index >= 0, index < tableView.tableColumns.count else { return nil }
            return tableView.tableColumns[index].identifier.rawValue
        }

        private func buildRowMenu(_ menu: NSMenu) {
            menu.removeAllItems()
            guard let row = clickedNetworkRow(), let net = row.network else { return }
            let header = NSMenuItem(title: "", action: nil, keyEquivalent: "")
            let model = net.routerModel ?? net.apName ?? net.vendor
            header.attributedTitle = NSAttributedString(
                string: "\(model)  ·  \(net.displaySSID)",
                attributes: [.font: NSFont.boldSystemFont(ofSize: 13), .foregroundColor: NSColor.labelColor]
            )
            header.isEnabled = false
            menu.addItem(header)
            let metrics = parent.viewModel.metrics(for: net)
            let detail = NSMenuItem(title: "", action: nil, keyEquivalent: "")
            detail.attributedTitle = NSAttributedString(
                string:
                    "\(net.signal) dBm  ·  noise \(net.noise.map(String.init) ?? "—")  ·  SNR \(net.snr.map(String.init) ?? "—")  ·  quality \(metrics?.qualityScore ?? 0)",
                attributes: [.font: NSFont.systemFont(ofSize: 10), .foregroundColor: NSColor.secondaryLabelColor]
            )
            detail.isEnabled = false
            menu.addItem(detail)
            menu.addItem(.separator())

            addItem(menu, "Show details", #selector(showDetails))
            addItem(menu, "Show in Spectrum", #selector(showInSpectrum))
            addItem(menu, "Show in History", #selector(showInHistory))
            addItem(menu, "Channel recommendation", #selector(showDetails))
            menu.addItem(.separator())
            addNotificationScopeItem(to: menu, ssid: net.ssid)
            menu.addItem(.separator())
            addItem(menu, "Copy cell", #selector(copyCell), key: "c")
            addItem(menu, "Copy row", #selector(copyRow))
            addItem(menu, "Copy BSSID", #selector(copyBSSID))
            addItem(menu, "Copy network report", #selector(copyRow))
        }

        /// Same scope list Settings → Alerts edits: an empty list means every
        /// network, otherwise only the listed SSIDs raise notifications.
        private func addNotificationScopeItem(to menu: NSMenu, ssid: String) {
            guard !ssid.isEmpty else { return }
            let scope = parent.viewModel.monitor.alerts.onlyNetworks

            let notifications = NSMenuItem(
                title: String(localized: "Notification settings"), action: nil, keyEquivalent: "")
            let submenu = NSMenu()
            notifications.submenu = submenu

            let allNetworks = NSMenuItem(
                title: String(localized: "All networks"),
                action: #selector(scopeAllNetworks), keyEquivalent: "")
            allNetworks.target = self
            allNetworks.state = scope.isEmpty ? .on : .off
            submenu.addItem(allNetworks)

            let thisNetwork = NSMenuItem(
                title: String(localized: "This network only"),
                action: #selector(scopeThisNetworkOnly), keyEquivalent: "")
            thisNetwork.target = self
            thisNetwork.state = scope == [ssid] ? .on : .off
            submenu.addItem(thisNetwork)

            if !scope.isEmpty {
                submenu.addItem(.separator())
                let inScope = scope.contains(ssid)
                let item = NSMenuItem(
                    title: String(localized: inScope ? "Remove network" : "Add network"),
                    action: inScope ? #selector(scopeRemoveNetwork) : #selector(scopeAddNetwork),
                    keyEquivalent: "")
                item.target = self
                submenu.addItem(item)
            }

            menu.addItem(notifications)
        }

        private func clickedSSID() -> String? {
            guard let net = clickedNetworkRow()?.network, !net.ssid.isEmpty else { return nil }
            return net.ssid
        }

        @objc private func scopeAllNetworks() {
            parent.viewModel.monitor.alerts.onlyNetworks = []
        }

        @objc private func scopeThisNetworkOnly() {
            guard let ssid = clickedSSID() else { return }
            parent.viewModel.monitor.alerts.onlyNetworks = [ssid]
        }

        @objc private func scopeAddNetwork() {
            guard let ssid = clickedSSID() else { return }
            var scope = parent.viewModel.monitor.alerts.onlyNetworks
            guard !scope.contains(ssid) else { return }
            scope.append(ssid)
            parent.viewModel.monitor.alerts.onlyNetworks = scope
        }

        @objc private func scopeRemoveNetwork() {
            guard let ssid = clickedSSID() else { return }
            parent.viewModel.monitor.alerts.onlyNetworks.removeAll { $0 == ssid }
        }

        private func addItem(_ menu: NSMenu, _ title: String, _ action: Selector, key: String = "") {
            let item = NSMenuItem(title: title, action: action, keyEquivalent: key)
            item.target = self
            menu.addItem(item)
        }

        private func selectClickedNetwork() {
            guard let net = clickedNetworkRow()?.network else { return }
            parent.viewModel.setSelection(ids: [net.id], primary: net.id)
        }

        @objc private func showDetails() {
            selectClickedNetwork()
            NotificationCenter.default.post(name: .lanfiShowInspector, object: nil)
        }

        @objc private func showInSpectrum() {
            selectClickedNetwork()
            Task { @MainActor in
                AppRouter.shared.request(.wifiPanel(WiFiPanel.spectrum.rawValue))
            }
        }

        @objc private func showInHistory() {
            selectClickedNetwork()
            Task { @MainActor in
                AppRouter.shared.request(.wifiPanel(WiFiPanel.history.rawValue))
            }
        }

        @objc func copyBSSID() {
            guard let row = clickedNetworkRow(), let net = row.network else { return }
            copyToPasteboard(net.bssid)
        }

        @objc func copyCell() {
            guard let row = clickedNetworkRow(),
                let tableView,
                tableView.clickedColumn >= 0,
                tableView.clickedColumn < tableView.tableColumns.count,
                let net = row.network
            else { return }
            let column = tableView.tableColumns[tableView.clickedColumn]
            copyToPasteboard(parent.viewModel.textForColumn(id: column.identifier.rawValue, net: net))
        }

        @objc func copyRow() {
            guard let net = clickedNetworkRow()?.network else { return }
            let columns = parent.viewModel.columnDefinitions
                .sorted { $0.order < $1.order }
                .filter { $0.isVisible }
            let text = columns.map { column in
                "\(column.displayTitle): \(parent.viewModel.textForColumn(id: column.id, net: net))"
            }.joined(separator: "\n")
            copyToPasteboard(text)
        }

        private func clickedNetworkRow() -> NetworkTableRow? {
            guard let tableView else { return nil }
            let row = tableView.clickedRow >= 0 ? tableView.clickedRow : tableView.selectedRow
            guard row >= 0, row < parent.viewModel.tableRows.count else { return nil }
            return parent.viewModel.tableRows[row]
        }

        private func copyToPasteboard(_ string: String) {
            guard !string.isEmpty else { return }
            Clipboard.copy(string)
        }

    }
}
