import Foundation

/// The one place that spells the app's local folder.
///
/// The app owned this path (`LanFiPaths`), but four package stores rebuilt
/// `~/Library/Application Support/LanFi` themselves, so the folder name lived
/// in five files. It lives here now; `LanFiPaths` adds the creation and the
/// test override on top.
public enum LanFiDirectory: Sendable {
    #if DEBUG
        private static let fixtureDirectory = FileManager.default.temporaryDirectory
            .appendingPathComponent("LanFi-Fixture-" + UUID().uuidString, isDirectory: true)
    #endif

    /// `Application Support/LanFi` or one of its subdirectories. The path only:
    /// nothing is created here, so a reader can ask for it safely.
    public static func support(subdirectory: String? = nil) -> URL {
        var directory = FileManager.default.urls(
            for: .applicationSupportDirectory, in: .userDomainMask
        )[0]
        .appendingPathComponent("LanFi", isDirectory: true)
        #if DEBUG
            if CommandLine.arguments.contains("--demo") || CommandLine.arguments.contains("--fixture-smoke") {
                directory = fixtureDirectory
            }
        #endif
        if let subdirectory {
            directory.appendPathComponent(subdirectory, isDirectory: true)
        }
        return directory
    }
}
