import Foundation

struct ScanSession: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    let createdAt: Date
    let networks: [NetworkModel]
    let annotations: [String: NetworkAnnotation]

    var networkCount: Int { networks.count }
    var displayName: String { name.isEmpty ? "Untitled session" : name }
}

final class SessionStore {
    private let directory: URL

    init(directory: URL? = nil) {
        self.directory = LanFiPaths.support(subdirectory: "Sessions", override: directory)
    }

    func save(name: String, networks: [NetworkModel], annotations: [String: NetworkAnnotation]) throws -> ScanSession {
        let session = ScanSession(
            id: UUID(),
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            createdAt: Date(),
            networks: networks,
            annotations: annotations
        )
        try file(at: fileURL(for: session)).write(session)
        return session
    }

    func sessions() -> [ScanSession] {
        let urls =
            (try? FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )) ?? []
        return
            urls
            .filter { $0.pathExtension == "json" }
            .compactMap { file(at: $0).decode(ScanSession.self) }
            .sorted {
                if $0.createdAt != $1.createdAt { return $0.createdAt > $1.createdAt }
                return $0.id.uuidString > $1.id.uuidString
            }
    }

    @discardableResult
    func delete(_ session: ScanSession) -> Bool {
        (try? FileManager.default.removeItem(at: fileURL(for: session))) != nil
    }

    private func fileURL(for session: ScanSession) -> URL {
        directory.appendingPathComponent("\(session.id.uuidString).json")
    }

    private func file(at url: URL) -> LocalJSONFile<ScanSession> {
        LocalJSONFile(url: url, dates: .millisecondsSince1970, pretty: true)
    }
}
