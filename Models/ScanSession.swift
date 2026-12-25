import Foundation

/// Decision for leaving an archive session with unsaved annotation edits.
enum SessionExitChoice: Equatable {
    case save
    case discard
    case cancel
}

struct ScanSession: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    let createdAt: Date
    let networks: [NetworkModel]
    var annotations: [String: NetworkAnnotation]

    var networkCount: Int { networks.count }
    var displayName: String { name.isEmpty ? "Untitled session" : name }
}

final class SessionStore {
    struct ListResult {
        let sessions: [ScanSession]
        let unreadCount: Int
        let error: LocalJSONFileError?
    }

    private let directory: URL
    private let io: LocalJSONFileIO

    init(directory: URL? = nil, io: LocalJSONFileIO = .live) {
        self.directory = LanFiPaths.support(subdirectory: "Sessions", override: directory)
        self.io = io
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

    /// Saves annotation edits back into an existing session snapshot. The id,
    /// name, creation date and networks stay untouched.
    @discardableResult
    func update(_ session: ScanSession, annotations: [String: NetworkAnnotation]) throws -> ScanSession {
        var updated = session
        updated.annotations = annotations
        try file(at: fileURL(for: updated)).write(updated)
        return updated
    }

    /// Lists every readable session and counts files that could not be read
    /// (damaged JSON, unsupported version, refused read) without hiding the
    /// valid ones next to them.
    func list() -> ListResult {
        let urls: [URL]
        do {
            urls = try FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: nil,
                options: [.skipsHiddenFiles]
            )
        } catch {
            if (error as? CocoaError)?.code == .fileNoSuchFile {
                return ListResult(sessions: [], unreadCount: 0, error: nil)
            }
            return ListResult(
                sessions: [], unreadCount: 0,
                error: .readFailed(error.localizedDescription))
        }
        var sessions: [ScanSession] = []
        var unreadCount = 0
        var firstError: LocalJSONFileError?
        for url in urls where url.pathExtension == "json" {
            do {
                if let session = try file(at: url).read() {
                    sessions.append(session)
                }
            } catch let error as LocalJSONFileError {
                if case .notFound = error { continue }
                unreadCount += 1
                if firstError == nil { firstError = error }
            } catch {
                unreadCount += 1
                if firstError == nil {
                    firstError = .readFailed(error.localizedDescription)
                }
            }
        }
        sessions.sort {
            if $0.createdAt != $1.createdAt { return $0.createdAt > $1.createdAt }
            return $0.id.uuidString > $1.id.uuidString
        }
        return ListResult(sessions: sessions, unreadCount: unreadCount, error: firstError)
    }

    func sessions() -> [ScanSession] {
        list().sessions
    }

    /// Deletes one session file. A refused delete throws instead of reporting
    /// a false success; a missing file returns `false`.
    @discardableResult
    func delete(_ session: ScanSession) throws -> Bool {
        try file(at: fileURL(for: session)).remove()
    }

    private func fileURL(for session: ScanSession) -> URL {
        directory.appendingPathComponent("\(session.id.uuidString).json")
    }

    private func file(at url: URL) -> LocalJSONFile<ScanSession> {
        LocalJSONFile(
            url: url, dates: .millisecondsSince1970, pretty: true, version: 1, io: io)
    }
}
