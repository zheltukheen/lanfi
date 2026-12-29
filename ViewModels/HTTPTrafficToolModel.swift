import Foundation
import SwiftUI
import LanFiCore

@MainActor
final class HTTPTrafficToolModel: ObservableObject {
    @Published private(set) var traffic: HARTraffic?
    @Published private(set) var fileName = ""
    @Published private(set) var isLoading = false
    @Published var errorMessage: String?
    @Published var search = ""
    @Published var hostFilter = ""
    @Published var statusFilter: HARStatusFilter = .all
    /// Redacts credentials in exports, the inspector and copied cURL commands.
    /// The loaded capture itself is never modified.
    @Published var redactExports = true
    @Published var selectedEntryID: String?

    private var task: Task<Void, Never>?
    private var loadID = 0

    /// The loaded capture narrowed to the visible table rows. Metrics and both
    /// exports read this same scope so they cannot disagree.
    private var scopedTraffic: HARTraffic? {
        guard let traffic else { return nil }
        return HARTraffic(
            version: traffic.version, creator: traffic.creator, entries: entries)
    }

    var insights: HARInsights? {
        scopedTraffic.map { HARTrafficAnalyzer.insights(for: $0) }
    }

    var hosts: [String] { traffic?.hosts ?? [] }

    var isFiltered: Bool {
        !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !hostFilter.isEmpty || statusFilter != .all
    }

    var entries: [HAREntry] {
        guard let traffic else { return [] }
        let term = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return traffic.entries.filter { entry in
            (hostFilter.isEmpty || entry.host == hostFilter)
                && statusFilter.matches(entry)
                && (term.isEmpty
                    || entry.request.url.lowercased().contains(term)
                    || entry.request.method.lowercased().contains(term)
                    || entry.response.mimeType.lowercased().contains(term))
        }
    }

    var selectedEntry: HAREntry? {
        guard let selectedEntryID else { return nil }
        return entries.first { $0.id == selectedEntryID }
    }

    private func resetLoadedCapture() {
        traffic = nil
        fileName = ""
        selectedEntryID = nil
    }

    private func resetFilters() {
        search = ""
        hostFilter = ""
        statusFilter = .all
    }

    @discardableResult
    func load(_ url: URL) -> Task<Void, Never>? {
        task?.cancel()
        resetLoadedCapture()
        resetFilters()
        isLoading = true
        errorMessage = nil
        loadID += 1
        let current = loadID
        let task = Task { [weak self] in
            guard let self else { return }
            do {
                let data = try Data(contentsOf: url)
                let parsed = try await Task.detached(priority: .userInitiated) {
                    try HARParser.parse(data: data)
                }.value
                guard !Task.isCancelled, self.loadID == current else { return }
                self.traffic = parsed
                // The HAR contributes host names only (server IP → host); no
                // URL, path or payload is kept. The index lets reverse-DNS
                // attribution name apps' connections that the HAR saw.
                DomainAttributionModel.shared.recordHTTPCapture(parsed)
                // Byte totals per host come from the archive's own transfer
                // sizes; still only host names and byte counts are kept.
                DomainTrafficHistoryModel.shared.recordHTTPCapture(parsed)
                self.fileName = url.lastPathComponent
                self.selectedEntryID = parsed.entries.first?.id
                if parsed.entries.isEmpty {
                    self.errorMessage = String(localized: "This HAR archive contains no requests.")
                }
            } catch {
                guard !Task.isCancelled, self.loadID == current else { return }
                self.errorMessage = error.localizedDescription
            }
            guard self.loadID == current else { return }
            self.isLoading = false
            self.task = nil
        }
        self.task = task
        return task
    }

    func clear() {
        loadID += 1
        task?.cancel()
        task = nil
        resetLoadedCapture()
        resetFilters()
        errorMessage = nil
        isLoading = false
    }

    func markdownReport() -> String {
        guard let scopedTraffic else { return "" }
        return HARTrafficAnalyzer.markdownReport(for: scopedTraffic, redacted: redactExports)
    }

    func csv() -> String {
        guard !entries.isEmpty else { return "" }
        return HARExport.csv(for: entries, redacted: redactExports)
    }

    func curl(for entry: HAREntry) -> String {
        HARExport.curl(for: entry, redacted: redactExports)
    }

    func headers(for display: [HARHeader]) -> [HARHeader] {
        redactExports ? HARRedaction.headers(display) : display
    }
}
