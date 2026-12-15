import Foundation

/// Which parts of the combined report to render. The report value keeps all
/// its data; the exporters read these flags, so the builder can preview and a
/// quick export can use every section without rebuilding the document.
public struct CombinedReportOptions: Codable, Equatable, Sendable {
    public var scan = true
    public var survey = true
    public var bands = true
    public var findings = true
    public var diagnostics = true
    public var speedTests = true
    public var events = true
    public var reliability = true
    public var decodedFields = true
    public var handoff = true
    public var drift = true
    /// Replaces SSIDs, BSSIDs and MACs with stable labels in every format.
    public var anonymize = false

    public static let all = CombinedReportOptions()

    public init() {}

    /// Stored as one JSON string in `@AppStorage`, so the builder reopens with
    /// the sections the user chose.
    public init(json: String) {
        guard let data = json.data(using: .utf8),
            let decoded = try? JSONDecoder().decode(Self.self, from: data)
        else {
            self = .all
            return
        }
        self = decoded
    }

    public var json: String {
        guard let data = try? JSONEncoder().encode(self) else { return "" }
        return String(decoding: data, as: UTF8.self)
    }

    public var enabledCount: Int {
        [
            scan, survey, bands, findings, diagnostics, speedTests, events, reliability,
            decodedFields, handoff, drift,
        ].filter { $0 }.count
    }
}
