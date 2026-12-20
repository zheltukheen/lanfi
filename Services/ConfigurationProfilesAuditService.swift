import Foundation

/// Reads installed configuration profiles with
/// `system_profiler SPConfigurationProfileDataType -json`. Read-only and
/// root-free; no profile is changed or validated.
enum ConfigurationProfilesAuditService {
    static func run() async -> ConfigurationProfilesReport {
        let output = await ShellOutput.run(
            "/usr/sbin/system_profiler", ["SPConfigurationProfileDataType", "-json"])
        return ConfigurationProfilesAnalyzer.report(
            profiles: ConfigurationProfilesParser.parse(output))
    }
}
