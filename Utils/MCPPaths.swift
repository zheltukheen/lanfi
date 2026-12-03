import Foundation

/// File locations shared by the app and the CLI MCP server.
enum MCPPaths {
    /// Latest live scan written by the running app. Agents read this, so they
    /// do not need Location access or a second CoreWLAN scan of their own.
    static var liveSnapshotURL: URL {
        LanFiPaths.support(subdirectory: "mcp").appendingPathComponent("latest-scan.json")
    }
}
