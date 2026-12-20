import Foundation

/// Reads mounted network shares, SMB session metadata and NFS mount options.
/// Every command is read-only and runs without root: `mount`, `smbutil
/// statshares -a -f json` and `nfsstat -m`.
enum NetworkSharesAuditService {
    static func run() async -> NetworkSharesReport {
        async let mountText = ShellOutput.run("/sbin/mount", [])
        async let smbText = ShellOutput.run("/usr/bin/smbutil", ["statshares", "-a", "-f", "json"])
        async let nfsText = ShellOutput.run("/usr/bin/nfsstat", ["-m"])
        let (mountsRaw, smbRaw, nfsRaw) = await (mountText, smbText, nfsText)

        let mounts = MountTableParser.parse(mountsRaw)
        let smbSessions = SMBSharesParser.parse(json: smbRaw)
        let nfsSessions = NFSStatParser.parse(nfsRaw)
        return NetworkSharesAnalyzer.report(
            mounts: mounts, smbSessions: smbSessions, nfsSessions: nfsSessions)
    }
}
