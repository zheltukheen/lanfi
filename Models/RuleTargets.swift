import AppKit
import Foundation
import LanFiCore

extension RuleTargetCatalog {
    /// Running applications plus the helpers that appear in a socket list but
    /// own no bundle of their own.
    @MainActor
    static func runningProcesses(
        connections: [OpenConnection] = []
    ) -> [RunningProcess] {
        var processes: [String: RunningProcess] = [:]
        for app in NSWorkspace.shared.runningApplications {
            guard !app.isTerminated, let name = app.localizedName, !name.isEmpty
            else { continue }
            let executable =
                app.executableURL?.lastPathComponent ?? app.bundleURL?.lastPathComponent ?? name
            processes["app|\(app.processIdentifier)"] = RunningProcess(
                name: name,
                pid: Int(app.processIdentifier),
                bundleIdentifier: app.bundleIdentifier,
                executable: executable)
        }
        // Helper processes (renderers, XPC services) never appear as running
        // applications, but they own sockets and are what the user sees in the
        // Sockets tab.
        for connection in connections {
            let key = "pid|\(connection.pid)"
            guard processes[key] == nil,
                !processes.values.contains(where: { $0.pid == connection.pid })
            else { continue }
            processes[key] = RunningProcess(
                name: connection.process,
                pid: connection.pid,
                bundleIdentifier: nil,
                executable: connection.process)
        }
        return Array(processes.values)
    }

    /// Applications in the usual install locations, read from their Info.plist
    /// rather than from the folder name.
    static func installedApplications(
        directories: [URL] = defaultApplicationDirectories()
    ) -> [ApplicationBundle] {
        let manager = FileManager.default
        var bundles: [ApplicationBundle] = []
        var seen = Set<String>()
        for directory in directories {
            let contents =
                (try? manager.contentsOfDirectory(
                    at: directory, includingPropertiesForKeys: nil,
                    options: [.skipsHiddenFiles])) ?? []
            for url in contents where url.pathExtension == "app" {
                let name = displayName(ofBundleAt: url) ?? url.deletingPathExtension().lastPathComponent
                let identifier = bundleIdentifier(ofBundleAt: url)
                let key = "\(url.standardizedFileURL.path)"
                guard seen.insert(key).inserted else { continue }
                bundles.append(
                    ApplicationBundle(
                        name: name, path: url.path, bundleIdentifier: identifier))
            }
        }
        return bundles
    }

    static func defaultApplicationDirectories() -> [URL] {
        var directories = [URL(fileURLWithPath: "/Applications", isDirectory: true)]
        if let home = FileManager.default.urls(for: .applicationDirectory, in: .userDomainMask).first {
            directories.append(home)
        }
        return directories
    }

    static func displayName(ofBundleAt url: URL) -> String? {
        guard
            let bundle = Bundle(url: url),
            let name =
                (bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String)
                    ?? (bundle.object(forInfoDictionaryKey: "CFBundleName") as? String),
            !name.isEmpty
        else { return nil }
        return name
    }

    static func bundleIdentifier(ofBundleAt url: URL) -> String? {
        Bundle(url: url)?.bundleIdentifier
    }

    /// Everything the picker can offer, discovered once when the sheet opens.
    @MainActor
    static func discover(connections: [OpenConnection] = []) -> [RuleTarget] {
        targets(
            running: runningProcesses(connections: connections),
            applications: installedApplications())
    }
}

// MARK: - Suggestions

/// Apps that hold sockets right now and are not covered by any rule yet: the
/// "one click away" list on the Rules tab.
enum RuleSuggestionBuilder {
    static func suggestions(
        connections: [OpenConnection], rules: [ConnectionBlockRule]
    ) -> [RuleTarget] {
        var counts: [String: (name: String, count: Int)] = [:]
        for connection in connections {
            guard !connection.isListener else { continue }
            let name = connection.applicationName
            guard !name.isEmpty else { continue }
            let key = name.lowercased()
            let current = counts[key]?.count ?? 0
            counts[key] = (name, current + 1)
        }
        let covered = Set(
            rules.filter { $0.isEnabled && $0.scope == .application }
                .map { $0.value.lowercased() })
        var ranked: [(count: Int, target: RuleTarget)] = []
        for (key, value) in counts where !covered.contains(key) {
            let detail =
                value.count == 1
                ? String(localized: "1 connection")
                : String(localized: "\(value.count) connections")
            let target = RuleTarget(
                id: "suggest|\(key)",
                name: value.name,
                detail: detail,
                scope: .application,
                value: value.name,
                kind: .socket)
            ranked.append((value.count, target))
        }
        ranked.sort { left, right in
            if left.count != right.count { return left.count > right.count }
            return left.target.name.localizedStandardCompare(right.target.name) == .orderedAscending
        }
        return ranked.map(\.target)
    }
}
