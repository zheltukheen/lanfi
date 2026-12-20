import Foundation

/// Reads `/etc/hosts`, `/etc/resolver` and the search domains from
/// `scutil --dns`. Read-only and root-free; no DNS query is sent.
enum ResolutionOverridesAuditService {
    static func run() async -> ResolutionOverridesReport {
        async let scutilText = ShellOutput.run("/usr/sbin/scutil", ["--dns"])
        let hostText = try? String(contentsOfFile: "/etc/hosts", encoding: .utf8)
        let hostsReadable = hostText != nil
        let hostsEntries = hostText.map(HostsParser.parse) ?? []

        let resolverFiles = readResolverFiles()
        let searchDomains = SearchDomainParser.parse(await scutilText)
        return ResolutionOverridesAnalyzer.report(
            hostsEntries: hostsEntries, hostsReadable: hostsReadable,
            resolverFiles: resolverFiles, searchDomains: searchDomains)
    }

    /// Returns nil when `/etc/resolver` exists but cannot be listed.
    private static func readResolverFiles() -> [ResolverFile]? {
        var isDirectory: ObjCBool = false
        guard FileManager.default.fileExists(atPath: "/etc/resolver", isDirectory: &isDirectory) else {
            return []
        }
        guard isDirectory.boolValue,
            let names = try? FileManager.default.contentsOfDirectory(atPath: "/etc/resolver")
        else { return nil }
        var files: [ResolverFile] = []
        for name in names.sorted() {
            guard
                let text = try? String(
                    contentsOfFile: "/etc/resolver/\(name)", encoding: .utf8)
            else {
                return nil
            }
            files.append(ResolverFileParser.parse(domain: name, text: text))
        }
        return files
    }
}
