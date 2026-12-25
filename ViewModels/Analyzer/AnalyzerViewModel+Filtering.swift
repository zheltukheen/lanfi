import Foundation
import Combine
import CoreWLAN
import LanFiCore
import AppKit
import SwiftUI
import CoreLocation
import UniformTypeIdentifiers

extension AnalyzerViewModel {
    // MARK: - Filtering & Sorting

    func configureScheduledReports() {
        scheduledReportTimer?.invalidate()
        scheduledReportTimer = nil
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: AppSettingsKey.reportsEnabled.rawValue),
            let folder = defaults.string(forKey: AppSettingsKey.reportsFolder.rawValue),
            !folder.isEmpty
        else { return }
        let minutes = max(defaults.integer(forKey: AppSettingsKey.reportsMinutes.rawValue), 5)
        scheduledReportTimer = Timer.scheduledTimer(withTimeInterval: Double(minutes) * 60, repeats: true) {
            [weak self] _ in
            Task { @MainActor in self?.writeScheduledReport() }
        }
    }

    func writeScheduledReport() {
        let defaults = UserDefaults.standard
        guard let folder = defaults.string(forKey: AppSettingsKey.reportsFolder.rawValue), !folder.isEmpty else {
            return
        }
        let format = defaults.string(forKey: AppSettingsKey.reportsFormat.rawValue) ?? "CSV"
        let ext: String
        switch format {
        case "PDF": ext = "pdf"
        case "Combined HTML": ext = "html"
        default: ext = "csv"
        }
        let url = URL(fileURLWithPath: folder, isDirectory: true)
            .appendingPathComponent("LanFi-Report-\(Self.fileTimestamp()).\(ext)")
        do {
            if format == "Combined HTML" {
                let report = CombinedReportBuilder.make(
                    networks: allNetworks,
                    analysis: analysis,
                    survey: SurveyStore().latestProject(),
                    diagnostics: nil,
                    speedTests: ThroughputHistoryStore().load(),
                    events: monitor.events,
                    annotations: annotations
                )
                let html = CombinedReportExporter.html(for: report)
                try html.write(to: url, atomically: true, encoding: .utf8)
            } else if format == "PDF" {
                let data = ScanReportExporter.makePDF(
                    title: "LanFi scan report", networks: allNetworks, columns: columnDefinitions
                ) { [weak self] id, network in
                    self?.textForColumn(id: id, net: network) ?? ""
                }
                try data.write(to: url, options: .atomic)
            } else {
                let exporter = ScanCSVExporter(
                    columns: columnDefinitions, formatter: columnFormatter,
                    expressions: expressionColumns, metrics: analysis.metricsByNetworkId)
                let csv = exporter.make(networks: allNetworks)
                try csv.write(to: url, atomically: true, encoding: .utf8)
            }
            sessionMessage = String(
                format: String(localized: "Scheduled report saved: %@"),
                url.lastPathComponent)
        } catch {
            // A scheduled export runs on a timer with nobody watching the folder:
            // saying "saved" after a failed write hid the only signal there was.
            presentError(
                String(
                    format: String(localized: "Could not save the scheduled report: %@"),
                    error.localizedDescription),
                title: String(localized: "Could not save the scheduled report"))
        }
    }

    func requestFilterUpdate() {
        // Простой debounce не нужен здесь, так как toggles нажимаются редко.
        // Выполняем сразу.
        applyFilters()
    }

    /// Parses the query field. A blank field removes the layer; a query that does
    /// not parse keeps the layer off and publishes the error for the field to
    /// show inline, so a half-typed condition never filters the table silently.
    func applyFilterQuery() {
        let text = filterQueryText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else {
            filterQueryExpression = nil
            filterQueryError = nil
            applyFilters()
            return
        }
        do {
            filterQueryExpression = try FilterQueryParser.parse(text)
            filterQueryError = nil
        } catch let error as FilterQueryError {
            filterQueryExpression = nil
            filterQueryError = error
        } catch {
            filterQueryExpression = nil
            filterQueryError = .missingOperand(position: 0)
        }
        applyFilters()
    }

    /// True when the query can become a row list, which is what decides whether
    /// the bar offers to save it as a filter.
    var canSaveFilterQuery: Bool {
        guard !filterQueryText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return false
        }
        return filterQueryExpression?.flatRows != nil
    }

    /// Saves a flat query through the same model the row editor edits, so the
    /// text and the rows can never hold two different predicates.
    func saveFilterQueryAsFilter() {
        let text = filterQueryText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let filter = CustomFilter(query: text, name: String(text.prefix(48))) else { return }
        saveCustomFilter(filter)
        activeFilterId = filter.id
        filterQueryText = ""
        applyFilters()
    }

    func applyFilters() {
        let allItems = Array(persistentNetworks.values)
        let query = searchText.lowercased()

        // 1. Filter
        var baseFiltered = allItems.filter { net in
            if !filterBand24 && net.band == .band24 { return false }
            if !filterBand5 && net.band == .band5 { return false }
            if !filterBand6 && net.band == .band6 { return false }
            if !filterOther && net.band == .unknown { return false }
            if !filterWiFi7 && net.generation == .mode11be { return false }
            if Double(net.signal) < minSignalThreshold { return false }

            if !query.isEmpty {
                let matches =
                    net.ssid.lowercased().contains(query) || net.bssid.lowercased().contains(query)
                    || net.vendor.lowercased().contains(query)
                if !matches { return false }
            }
            return true
        }

        baseFilteredNetworks = baseFiltered

        // 2. Quick Filters (Sidebar)
        for (columnID, values) in quickFilters where !values.isEmpty {
            guard columnDefinitions.first(where: { $0.id == columnID })?.isVisible == true else { continue }
            baseFiltered = baseFiltered.filter { values.contains(textForColumn(id: columnID, net: $0)) }
        }
        if let activeFilter {
            baseFiltered = baseFiltered.filter {
                activeFilter.matches(
                    $0,
                    metrics: analysis.metrics(for: $0.id),
                    connectedBSSID: currentConnectedBSSID
                )
            }
        }
        // 2b. The query field refines whatever the chips and the rule left, so a
        // typed condition composes with them instead of replacing them.
        if let filterQueryExpression {
            baseFiltered = baseFiltered.filter {
                filterQueryExpression.matches(
                    $0,
                    metrics: analysis.metrics(for: $0.id),
                    connectedBSSID: currentConnectedBSSID
                )
            }
        }

        var filtered = baseFiltered

        // 3. Sort: a column id and a `field:<key>` key take the same path, so a
        // promoted field column sorts (and ties on id) like a built-in one.
        filtered = NetworkSorter(formatter: columnFormatter)
            .sorted(filtered, by: currentSortKey, ascending: isSortAscending)

        self.networks = filtered
        self.tableRows = NetworkGrouper.rows(
            for: filtered,
            mode: groupMode,
            metricsByNetworkId: analysis.metricsByNetworkId,
            annotationsByNetworkId: annotations
        )
        if let selectedId = selectedNetworkId, !filtered.contains(where: { $0.id == selectedId }) {
            selectedNetworkId = nil
        }
        publishMCPSnapshotIfNeeded()
    }
}
