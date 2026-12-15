import Foundation

/// P3.9 — the `ssh` command behind "Open in Terminal".
///
/// Pure and fully quoted: the fields come from a saved sensor or a scan result,
/// so every piece is wrapped for the shell and no password or key material is
/// ever read, generated or stored. Key-based login is the user's own setup.
public struct SSHLaunchCommand: Equatable, Sendable {
    public var host: String
    public var user: String
    public var port: Int
    public var identityFile: String?

    public init(host: String, user: String = "", port: Int = 22, identityFile: String? = nil) {
        self.host = host
        self.user = user
        self.port = port
        self.identityFile = identityFile
    }

    /// The executable line, ready for Terminal.
    public var command: String {
        var parts = ["ssh"]
        if port > 0 && port != 22 {
            parts.append("-p")
            parts.append(String(port))
        }
        if let identity = identityFile?.trimmingCharacters(in: .whitespacesAndNewlines),
            !identity.isEmpty
        {
            parts.append("-i")
            parts.append(Self.quote(identity))
        }
        parts.append(Self.quote(user.isEmpty ? host : "\(user)@\(host)"))
        return parts.joined(separator: " ")
    }

    /// Worth offering the action at all: a host is required and it must not
    /// contain whitespace, which would make the destination unparseable.
    public var isUsable: Bool {
        let trimmed = host.trimmingCharacters(in: .whitespacesAndNewlines)
        return !trimmed.isEmpty && !trimmed.contains(where: { $0.isWhitespace })
    }

    /// Human-readable form for headers and copy actions (`ssh user@host:port`).
    public var summary: String {
        "ssh \(user.isEmpty ? "" : "\(user)@")\(host):\(port)"
    }

    /// Single-quote shell escaping: `O'Brien` → `'O'\''Brien'`.
    public static func quote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }
}
