import Foundation

/// Which parts of the combined report to render. The report value keeps all
/// its data; the exporters read these flags, so the builder can preview and a
/// quick export can use every section without rebuilding the document.
struct CombinedReportOptions: Codable, Equatable, Sendable {
    var scan = true
    var survey = true
    var bands = true
    var findings = true
    var diagnostics = true
    var speedTests = true
    var events = true
    var reliability = true
    var decodedFields = true
    /// Replaces SSIDs, BSSIDs and MACs with stable labels in every format.
    var anonymize = false

    static let all = CombinedReportOptions()

    init() {}

    /// Stored as one JSON string in `@AppStorage`, so the builder reopens with
    /// the sections the user chose.
    init(json: String) {
        guard let data = json.data(using: .utf8),
            let decoded = try? JSONDecoder().decode(Self.self, from: data)
        else {
            self = .all
            return
        }
        self = decoded
    }

    var json: String {
        guard let data = try? JSONEncoder().encode(self) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    var enabledCount: Int {
        [
            scan, survey, bands, findings, diagnostics, speedTests, events, reliability,
            decodedFields,
        ].filter { $0 }.count
    }
}
