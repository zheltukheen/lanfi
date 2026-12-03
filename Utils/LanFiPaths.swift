import Foundation

/// Where LanFi keeps its local state. A dozen stores each rebuilt
/// `Application Support/LanFi[/Sub]`, created it and formats dates their own
/// way; the directory part lives here so the layout cannot drift per store.
enum LanFiPaths {
    /// `Application Support/LanFi` or one of its subdirectories, created on
    /// demand. `override` is the test (and `--directory`) hook: it replaces the
    /// whole path, subdirectory included, exactly as the stores did before.
    static func support(subdirectory: String? = nil, override: URL? = nil) -> URL {
        let directory: URL
        if let override {
            directory = override
        } else {
            var base =
                FileManager.default.urls(
                    for: .applicationSupportDirectory, in: .userDomainMask)[0]
                .appendingPathComponent("LanFi", isDirectory: true)
            if let subdirectory {
                base.appendPathComponent(subdirectory, isDirectory: true)
            }
            directory = base
        }
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }
}
