import SwiftUI
import AppKit
import LanFiCore

struct RawDataView: View {
    @ObservedObject var viewModel: AnalyzerViewModel
    @State private var expandedRows: Set<String> = []

    var body: some View {
        ZStack {
            Theme.Surface.panel
                .edgesIgnoringSafeArea(.all)

            if viewModel.selectedNetworkIds.count > 1 {
                MultiNetworkComparisonView(viewModel: viewModel)
            } else if let network = viewModel.selectedNetwork {
                let rows = RawDataPresentation.rows(for: network)
                if rows.isEmpty {
                    AppEmptyState(icon: "list.bullet.rectangle", title: Text("No records"))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    VStack(spacing: 0) {
                        ToolkitHeaderBar {
                            Text(verbatim: network.displaySSID)
                                .lineLimit(1)
                        } trailing: {
                            Button {
                                viewModel.exportRawDataCSV(for: network)
                            } label: {
                                Label("Export CSV", systemImage: "square.and.arrow.up")
                            }
                            Button {
                                Clipboard.copy(RawDataPresentation.copyText(for: network))
                            } label: {
                                Label("Copy All IEs", systemImage: "doc.on.doc")
                            }
                        }
                        RawDataTableView(rows: rows, expandedIds: $expandedRows)
                    }
                }
            } else {
                AppEmptyState(
                    icon: "list.bullet.rectangle",
                    title: Text("Select a network to view raw data")
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .textSelection(.enabled)
        .onChange(of: viewModel.selectedNetworkId) { _ in
            expandedRows.removeAll()
        }
    }
}

struct RawDataTableView: NSViewRepresentable {
    let rows: [RawDataElementRow]
    @Binding var expandedIds: Set<String>

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        let tableView = NSTableView()

        scrollView.scrollerStyle = .overlay
        scrollView.autohidesScrollers = true

        tableView.delegate = context.coordinator
        tableView.dataSource = context.coordinator
        tableView.columnAutoresizingStyle = .noColumnAutoresizing
        tableView.allowsColumnReordering = false
        tableView.allowsColumnResizing = true
        tableView.usesAlternatingRowBackgroundColors = true
        tableView.gridStyleMask = []
        tableView.intercellSpacing = NSSize(width: 0, height: 0)
        tableView.headerView = NSTableHeaderView()
        tableView.rowHeight = 28
        // A click anywhere on an information-element row expands it. The
        // disclosure triangle remains the affordance, but it is no longer the
        // only place that responds: a 14 pt target was easy to miss.
        tableView.target = context.coordinator
        tableView.action = #selector(Coordinator.rowClicked)

        let idColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("id"))
        idColumn.title = String(localized: "ID")
        idColumn.width = 60
        idColumn.headerCell = PaddedHeaderCell(textCell: String(localized: "ID"))
        idColumn.headerCell.alignment = .left

        let lengthColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("length"))
        lengthColumn.title = String(localized: "Length")
        lengthColumn.width = 70
        lengthColumn.headerCell = PaddedHeaderCell(textCell: String(localized: "Length"))
        lengthColumn.headerCell.alignment = .right

        let elementColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("element"))
        elementColumn.title = String(localized: "Information Element")
        elementColumn.width = 260
        elementColumn.headerCell = PaddedHeaderCell(textCell: String(localized: "Information Element"))
        elementColumn.headerCell.alignment = .left

        let detailsColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("details"))
        detailsColumn.title = String(localized: "Details")
        detailsColumn.width = 520
        detailsColumn.headerCell = PaddedHeaderCell(textCell: String(localized: "Details"))
        detailsColumn.headerCell.alignment = .left

        let decodedColumn = NSTableColumn(identifier: NSUserInterfaceItemIdentifier("decoded"))
        decodedColumn.title = String(localized: "Decoded field")
        decodedColumn.width = 240
        decodedColumn.headerCell = PaddedHeaderCell(textCell: String(localized: "Decoded field"))
        decodedColumn.headerCell.alignment = .left

        tableView.addTableColumn(idColumn)
        tableView.addTableColumn(lengthColumn)
        tableView.addTableColumn(elementColumn)
        tableView.addTableColumn(detailsColumn)
        tableView.addTableColumn(decodedColumn)

        scrollView.documentView = tableView
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = true

        context.coordinator.tableView = tableView
        let menu = NSMenu()
        menu.addItem(
            NSMenuItem(
                title: "Copy information element",
                action: #selector(Coordinator.copySelectedIE), keyEquivalent: ""
            )
        )
        menu.items.first?.target = context.coordinator
        tableView.menu = menu
        return scrollView
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        guard let tableView = nsView.documentView as? NSTableView else { return }
        context.coordinator.parent = self
        tableView.reloadData()
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    final class Coordinator: NSObject, NSTableViewDataSource, NSTableViewDelegate {
        var parent: RawDataTableView
        weak var tableView: NSTableView?

        init(_ parent: RawDataTableView) {
            self.parent = parent
        }

        func numberOfRows(in tableView: NSTableView) -> Int {
            rowItems().count
        }

        func tableView(_ tableView: NSTableView, viewFor tableColumn: NSTableColumn?, row: Int) -> NSView? {
            guard let column = tableColumn,
                row >= 0,
                row < rowItems().count
            else { return nil }

            let item = rowItems()[row]
            let id = column.identifier.rawValue

            switch id {
            case "id":
                let cell =
                    tableView.makeView(withIdentifier: WiFiTableCellView.identifier, owner: self) as? WiFiTableCellView
                    ?? {
                        let view = WiFiTableCellView()
                        view.identifier = WiFiTableCellView.identifier
                        return view
                    }()
                let text = item.isDetail ? "" : item.element.displayId
                cell.configure(
                    text: text, isConnected: false, alignment: .left, highlightConnected: false,
                    style: item.isDetail ? .secondary : .standard)
                return cell
            case "length":
                let cell =
                    tableView.makeView(withIdentifier: WiFiTableCellView.identifier, owner: self) as? WiFiTableCellView
                    ?? {
                        let view = WiFiTableCellView()
                        view.identifier = WiFiTableCellView.identifier
                        return view
                    }()
                let text: String
                if item.isDetail {
                    text = ""
                } else {
                    let suffix = item.element.length == 1 ? "byte" : "bytes"
                    text = "\(item.element.length) \(suffix)"
                }
                cell.configure(
                    text: text, isConnected: false, alignment: .right, highlightConnected: false,
                    style: item.isDetail ? .secondary : .standard)
                return cell
            case "element":
                if item.isDetail {
                    let cell =
                        tableView.makeView(withIdentifier: WiFiTableCellView.identifier, owner: self)
                        as? WiFiTableCellView
                        ?? {
                            let view = WiFiTableCellView()
                            view.identifier = WiFiTableCellView.identifier
                            return view
                        }()
                    let text = "   \(item.detailLabel ?? "")"
                    cell.configure(
                        text: text, isConnected: false, alignment: .left, highlightConnected: false, style: .secondary)
                    return cell
                } else {
                    let cell =
                        tableView.makeView(withIdentifier: DisclosureTableCellView.identifier, owner: self)
                        as? DisclosureTableCellView
                        ?? {
                            let view = DisclosureTableCellView()
                            view.identifier = DisclosureTableCellView.identifier
                            return view
                        }()
                    let isExpanded = parent.expandedIds.contains(item.element.id)
                    cell.configure(title: item.element.name, isExpanded: isExpanded)
                    return cell
                }
            case "details":
                let cell =
                    tableView.makeView(withIdentifier: WiFiTableCellView.identifier, owner: self) as? WiFiTableCellView
                    ?? {
                        let view = WiFiTableCellView()
                        view.identifier = WiFiTableCellView.identifier
                        return view
                    }()
                let text = item.isDetail ? (item.detailValue ?? "") : item.element.summary
                cell.configure(
                    text: text, isConnected: false, alignment: .left, highlightConnected: false,
                    style: item.isDetail ? .secondary : .standard)
                return cell
            case "decoded":
                let cell =
                    tableView.makeView(withIdentifier: WiFiTableCellView.identifier, owner: self) as? WiFiTableCellView
                    ?? {
                        let view = WiFiTableCellView()
                        view.identifier = WiFiTableCellView.identifier
                        return view
                    }()
                let text: String
                if item.isDetail {
                    text = ""
                } else if let value = item.row.decodedValue, let key = item.row.decodedKey {
                    text = "\(key) · \(value)"
                } else {
                    text = "—"
                }
                cell.configure(
                    text: text, isConnected: false, alignment: .left, highlightConnected: false,
                    style: .secondary)
                return cell
            default:
                return nil
            }
        }

        func tableView(_ tableView: NSTableView, heightOfRow row: Int) -> CGFloat {
            tableView.rowHeight
        }

        @objc func copySelectedIE() {
            guard let tableView else { return }
            let items = rowItems()
            let row = tableView.clickedRow >= 0 ? tableView.clickedRow : tableView.selectedRow
            guard row >= 0, row < items.count else { return }
            let item = items[row]
            var lines = [
                "\(item.element.name) (ID \(item.element.elementId), \(item.element.length) bytes)"
            ]
            lines.append(contentsOf: item.element.detailLines)
            if let key = item.row.decodedKey, let value = item.row.decodedValue {
                lines.append("Decoded \(key): \(value)")
            }
            if !item.element.rawHex.isEmpty {
                lines.append("Raw: \(item.element.rawHex)")
            }
            Clipboard.copy(lines.joined(separator: "\n"))
        }

        @objc func rowClicked() {
            guard let tableView else { return }
            let row = tableView.clickedRow
            let items = rowItems()
            guard row >= 0, row < items.count, !items[row].isDetail else { return }
            toggleRow(row)
        }

        private func toggleRow(_ row: Int) {
            let items = rowItems()
            guard row >= 0, row < items.count else { return }
            let element = items[row].element
            if parent.expandedIds.contains(element.id) {
                parent.expandedIds.remove(element.id)
            } else {
                parent.expandedIds.insert(element.id)
            }
            guard let tableView = tableView else { return }
            NSAnimationContext.runAnimationGroup { context in
                context.duration = 0.2
                context.allowsImplicitAnimation = true
                tableView.beginUpdates()
                tableView.reloadData()
                tableView.endUpdates()
            }
        }

        private struct RowItem {
            let row: RawDataElementRow
            let detailLabel: String?
            let detailValue: String?

            var element: InformationElement { row.element }
            var isDetail: Bool { detailLabel != nil }
        }

        private func rowItems() -> [RowItem] {
            var items: [RowItem] = []
            for row in parent.rows {
                let element = row.element
                items.append(RowItem(row: row, detailLabel: nil, detailValue: nil))
                if parent.expandedIds.contains(element.id) {
                    items.append(
                        RowItem(row: row, detailLabel: "Element ID", detailValue: "\(element.elementId)"))
                    let suffix = element.length == 1 ? "byte" : "bytes"
                    items.append(
                        RowItem(row: row, detailLabel: "Length", detailValue: "\(element.length) \(suffix)"))
                    if let key = row.decodedKey, let value = row.decodedValue {
                        items.append(
                            RowItem(row: row, detailLabel: "Decoded field", detailValue: "\(key) · \(value)"))
                    }
                    for line in element.detailLines {
                        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
                        if trimmed.isEmpty { continue }
                        if let range = trimmed.range(of: ":") {
                            let label = String(trimmed[..<range.lowerBound]).trimmingCharacters(
                                in: .whitespacesAndNewlines)
                            let value = String(trimmed[range.upperBound...]).trimmingCharacters(
                                in: .whitespacesAndNewlines)
                            items.append(RowItem(row: row, detailLabel: label, detailValue: value))
                        } else {
                            items.append(RowItem(row: row, detailLabel: "Detail", detailValue: trimmed))
                        }
                    }
                }
            }
            return items
        }
    }
}

private func copyAll(_ elements: [InformationElement]) {
    let text = elements.map { element in
        var lines = ["\(element.name) (ID \(element.elementId), \(element.length) bytes)"]
        lines.append(contentsOf: element.detailLines)
        if !element.rawHex.isEmpty { lines.append("Raw: \(element.rawHex)") }
        return lines.joined(separator: "\n")
    }.joined(separator: "\n\n")
    Clipboard.copy(text)
}
