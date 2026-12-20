import Foundation

/// Queries `time.apple.com` with `sntp -t 3` and reports the clock offset.
/// No clock-setting flags are passed and no root is needed.
enum ClockSyncAuditService {
    static func run() async -> ClockSyncReport {
        let output = await ShellOutput.run("/usr/bin/sntp", ["-t", "3", "time.apple.com"])
        return ClockSyncAnalyzer.report(output: output)
    }
}
