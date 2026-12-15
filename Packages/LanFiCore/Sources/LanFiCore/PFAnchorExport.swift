import Foundation

/// A pf anchor file that the user can review and load by hand.
///
/// LanFi never runs `pfctl` and never asks for administrator rights: the app
/// only prepares text. Rules whose scope pf cannot express are counted, not
/// silently dropped. macOS treats pf as unsupported API, hence the explicit
/// "load it yourself" boundary.
public struct PFAnchorPlan: Equatable, Sendable {
    /// The anchor every generated line belongs to. Callers must not rename it:
    /// the load command and the exported file use the same name.
    public static let anchorName = "com.lanfi.rules"

    public let lines: [String]
    /// Rules whose scope pf cannot express (application, process, PID).
    public let unsupportedCount: Int
    /// Disabled rules are not exported and are not counted as unsupported.
    public let skippedDisabledCount: Int

    public init(lines: [String], unsupportedCount: Int, skippedDisabledCount: Int) {
        self.lines = lines
        self.unsupportedCount = unsupportedCount
        self.skippedDisabledCount = skippedDisabledCount
    }

    public var isEmpty: Bool { lines.isEmpty }

    public var text: String {
        var output = [
            "# LanFi pf anchor — generated from Connection rules.",
            "# pf cannot match an application or a PID; those rules stay advisory.",
            "# pf only evaluates an anchor that the main ruleset references.",
            "# Add this line once to /etc/pf.conf, after Apple's anchors:",
            "#   anchor \"\(Self.anchorName)\"",
            "# Then load this file yourself with administrator rights:",
            "#   sudo pfctl -a \(Self.anchorName) -f /path/to/this-file",
            "",
        ]
        output.append(contentsOf: lines)
        return output.joined(separator: "\n") + "\n"
    }

    /// The exact command the user has to run; the app never runs it. The
    /// anchor must already be referenced from the main ruleset.
    public func loadCommand(path: String) -> String {
        "pfctl -a \(Self.anchorName) -f \(path)"
    }

    /// The one line that has to exist in `/etc/pf.conf` for the anchor to be
    /// evaluated at all; loading an unreferenced anchor changes nothing.
    public var anchorReference: String { "anchor \"\(Self.anchorName)\"" }
}

public enum PFAnchorExporter {
    /// Only these scopes can be expressed as pf rules. The value must be a
    /// single token: a newline or a brace would turn a rule into several, so
    /// invalid values are skipped rather than emitted.
    public static func plan(for rules: [ConnectionBlockRule]) -> PFAnchorPlan {
        var lines: [String] = []
        var unsupported = 0
        var skippedDisabled = 0

        for rule in rules {
            guard rule.isEnabled else {
                skippedDisabled += 1
                continue
            }
            let value = rule.value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty else { continue }
            switch rule.scope {
            case .remoteHost:
                guard isValidHost(value) else { continue }
                lines.append("block drop out quick proto { tcp udp } to \(value)")
            case .port:
                guard isValidPort(value) else { continue }
                lines.append("block drop out quick proto { tcp udp } to any port \(value)")
            case .user:
                guard isValidUserName(value) else { continue }
                lines.append("block drop out quick user \(value)")
            case .application, .process, .pid:
                unsupported += 1
            }
        }

        // Deterministic output: pf evaluates in order, and a stable file makes
        // diffs and reviews meaningful. Identical lines are emitted once.
        var seen = Set<String>()
        let unique = lines.filter { seen.insert($0).inserted }.sorted()
        return PFAnchorPlan(
            lines: unique, unsupportedCount: unsupported,
            skippedDisabledCount: skippedDisabled)
    }

    private static func isValidHost(_ value: String) -> Bool {
        value.range(of: #"^[A-Za-z0-9._:%-]+$"#, options: .regularExpression) != nil
    }

    private static func isValidPort(_ value: String) -> Bool {
        guard let port = Int(value) else { return false }
        return (1...65535).contains(port)
    }

    private static func isValidUserName(_ value: String) -> Bool {
        value.range(of: #"^[A-Za-z0-9._-]+$"#, options: .regularExpression) != nil
    }
}
