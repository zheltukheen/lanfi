import AppKit
import Foundation
import LanFiCore
import UniformTypeIdentifiers

/// P3.6 — keeps a week of hourly byte totals per host, folded from the HAR
/// archives the user opens on HTTP Traffic.
///
/// It records only when the user opens an archive (there is no background
/// sampling here): the HAR is the only place LanFi learns a host and the bytes
/// it transferred. Host names and byte counts are the whole store — URLs,
/// paths, query strings, cookies and payload never reach it.
@MainActor
final class DomainTrafficHistoryModel: ObservableObject {
    static let shared = DomainTrafficHistoryModel()

    @Published private(set) var history: DomainTrafficHistory = .empty
    @Published private(set) var lastRecordedAt: Date?

    private let fileURL: URL

    init(fileURL: URL = DomainTrafficHistoryModel.defaultFileURL) {
        self.fileURL = fileURL
        load()
    }

    nonisolated static var defaultFileURL: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LanFi", isDirectory: true)
            .appendingPathComponent("domain-traffic-history.json")
    }

    var topDomainsToday: [(domain: String, volume: TrafficVolume)] {
        history.topDomains()
    }

    var todayTotal: TrafficVolume {
        history.dayTotal()
    }

    func recordHTTPCapture(_ traffic: HARTraffic) {
        let now = Date()
        guard history.record(traffic, at: now) else { return }
        history.prune(now: now)
        lastRecordedAt = now
        save()
    }

    func reset() {
        history = .empty
        save()
    }

    func exportCSV() {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = "LanFi-domain-traffic.csv"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? history.csv().write(to: url, atomically: true, encoding: .utf8)
    }

    // MARK: - Persistence

    private func load() {
        guard let data = try? Data(contentsOf: fileURL),
            let decoded = try? JSONDecoder().decode(DomainTrafficHistory.self, from: data)
        else { return }
        history = decoded
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(history) else { return }
        try? FileManager.default.createDirectory(
            at: fileURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: fileURL, options: .atomic)
    }
}
