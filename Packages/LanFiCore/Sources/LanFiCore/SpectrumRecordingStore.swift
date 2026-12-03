import Foundation

/// Saves spectrum recordings next to the app's other local data
/// (`~/Library/Application Support/LanFi/spectrum-recordings`). Like captures,
/// a recording never leaves the Mac.
public enum SpectrumRecordingStore: Sendable {
    public static var directory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LanFi", isDirectory: true)
            .appendingPathComponent("spectrum-recordings", isDirectory: true)
    }

    public static func save(_ recording: SpectrumRecording, name: String) throws -> URL {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = directory.appendingPathComponent(fileName(for: name))
        try recording.data().write(to: url, options: .atomic)
        return url
    }

    public static func load(_ url: URL) throws -> SpectrumRecording {
        try SpectrumRecording.decode(Data(contentsOf: url))
    }

    /// Saved recordings, newest first. A file that fails to decode is left on
    /// disk rather than deleted; opening it reports why it cannot be replayed.
    public static func recordings() -> [URL] {
        let contents =
            (try? FileManager.default.contentsOfDirectory(
                at: directory, includingPropertiesForKeys: [.contentModificationDateKey]
            )) ?? []
        return
            contents
            .filter { $0.pathExtension == "lanfispectrum" }
            .sorted { lhs, rhs in
                let left =
                    (try? lhs.resourceValues(forKeys: [.contentModificationDateKey]))?
                    .contentModificationDate ?? .distantPast
                let right =
                    (try? rhs.resourceValues(forKeys: [.contentModificationDateKey]))?
                    .contentModificationDate ?? .distantPast
                return left > right
            }
    }

    public static func defaultName(for recording: SpectrumRecording) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH.mm.ss"
        return "Spectrum \(formatter.string(from: recording.startedAt))"
    }

    private static func fileName(for name: String) -> String {
        let cleaned =
            name
            .replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: ".")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let base = cleaned.isEmpty ? "Spectrum recording" : cleaned
        return base.hasSuffix(".lanfispectrum") ? base : base + ".lanfispectrum"
    }
}
