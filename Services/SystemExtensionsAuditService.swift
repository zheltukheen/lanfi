import Foundation

/// Lists installed system extensions with `systemextensionsctl list`.
/// Read-only and root-free.
enum SystemExtensionsAuditService {
    static func run() async -> SystemExtensionsReport {
        let output = await ShellOutput.run("/usr/bin/systemextensionsctl", ["list"])
        return SystemExtensionsAnalyzer.report(extensions: SystemExtensionsParser.parse(output))
    }
}
