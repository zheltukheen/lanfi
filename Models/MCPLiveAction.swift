import Foundation
import LanFiCore

/// The on-disk protocol. Every method takes the directory so tests can point it
/// at a temporary folder; the app and CLI use `defaultDirectory`.
enum MCPLiveActionStore {
    static var defaultDirectory: URL {
        LanFiPaths.support(subdirectory: "mcp").appendingPathComponent("live", isDirectory: true)
    }

    private static var inbox: (URL) -> URL {
        { $0.appendingPathComponent("inbox", isDirectory: true) }
    }

    private static var outbox: (URL) -> URL {
        { $0.appendingPathComponent("outbox", isDirectory: true) }
    }

    /// One value per file in the mailbox, with the same date strategy on both
    /// sides of the queue.
    private static func requestFile(at url: URL) -> LocalJSONFile<MCPLiveActionRequest> {
        LocalJSONFile(url: url, dates: .iso8601, sortedKeys: true)
    }

    private static func responseFile(at url: URL) -> LocalJSONFile<MCPLiveActionResponse> {
        LocalJSONFile(url: url, dates: .iso8601, sortedKeys: true)
    }

    private static func prepare(_ directory: URL) throws {
        for folder in [inbox(directory), outbox(directory)] {
            try FileManager.default.createDirectory(
                at: folder, withIntermediateDirectories: true,
                attributes: [.posixPermissions: 0o700])
        }
    }

    /// Writes one request and returns its id.
    @discardableResult
    static func submit(
        _ request: MCPLiveActionRequest, directory: URL = defaultDirectory
    ) throws -> UUID {
        try prepare(directory)
        try requestFile(
            at: inbox(directory).appendingPathComponent("\(request.id.uuidString).json")
        ).write(request)
        return request.id
    }

    /// Requests waiting for the app, oldest first. Undecodable files are
    /// ignored so one bad writer cannot stall the queue.
    static func pending(directory: URL = defaultDirectory) -> [MCPLiveActionRequest] {
        guard
            let files = try? FileManager.default.contentsOfDirectory(
                at: inbox(directory), includingPropertiesForKeys: nil)
        else { return [] }
        return
            files
            .filter { $0.pathExtension == "json" }
            .compactMap { requestFile(at: $0).decode(MCPLiveActionRequest.self) }
            .sorted { $0.createdAt < $1.createdAt }
    }

    /// Removes a request once the app has taken it. A crash loses that one
    /// request; the caller sees a timeout and can retry.
    static func take(_ request: MCPLiveActionRequest, directory: URL = defaultDirectory) {
        try? FileManager.default.removeItem(
            at: inbox(directory).appendingPathComponent("\(request.id.uuidString).json"))
    }

    static func respond(
        _ response: MCPLiveActionResponse, directory: URL = defaultDirectory
    ) throws {
        try prepare(directory)
        try responseFile(
            at: outbox(directory).appendingPathComponent("\(response.id.uuidString).json")
        ).write(response)
    }

    static func response(
        id: UUID, directory: URL = defaultDirectory
    ) -> MCPLiveActionResponse? {
        let url = outbox(directory).appendingPathComponent("\(id.uuidString).json")
        return responseFile(at: url).decode(MCPLiveActionResponse.self)
    }

    /// Blocks the calling thread until the response appears or the deadline
    /// passes. CLI handlers run this off the main thread.
    static func waitForResponse(
        id: UUID, directory: URL = defaultDirectory, timeout: TimeInterval
    ) -> MCPLiveActionResponse? {
        let deadline = Date().addingTimeInterval(max(0, timeout))
        while Date() < deadline {
            if let response = response(id: id, directory: directory) {
                return response
            }
            Thread.sleep(forTimeInterval: 0.1)
        }
        return response(id: id, directory: directory)
    }

    /// Removes responses and abandoned requests older than `age`, so the folder
    /// does not grow forever.
    static func prune(directory: URL = defaultDirectory, olderThan age: TimeInterval = 600) {
        let cutoff = Date().addingTimeInterval(-max(60, age))
        for folder in [inbox(directory), outbox(directory)] {
            guard
                let files = try? FileManager.default.contentsOfDirectory(
                    at: folder, includingPropertiesForKeys: [.contentModificationDateKey])
            else { continue }
            for file in files {
                let modified =
                    (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?
                    .contentModificationDate
                if let modified, modified < cutoff {
                    try? FileManager.default.removeItem(at: file)
                }
            }
        }
    }
}
