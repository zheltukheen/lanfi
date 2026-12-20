import Foundation

/// One SMB session reported by `smbutil statshares -a -f json`.
struct SMBSessionInfo: Identifiable, Equatable, Sendable {
    let id: String
    let share: String
    let server: String?
    let userID: Int?
    let version: String?
    let signingActive: Bool?
    let encryptionActive: String?
    let encryptionRequired: Bool?

    var encryptionOff: Bool {
        guard let encryptionActive else { return false }
        return encryptionActive.uppercased() == "OFF"
    }

    var isLegacyDialect: Bool {
        guard let version else { return false }
        return version.hasPrefix("SMB_1")
    }
}

/// One line of `mount(8)` output.
struct MountEntry: Identifiable, Equatable, Sendable {
    let id: String
    let special: String
    let mountPoint: String
    let fsType: String
    let mountedBy: String?

    var isNetwork: Bool {
        let type = fsType.lowercased()
        return type == "smbfs" || type == "afpfs" || type == "nfs" || type.hasPrefix("webdav")
    }
}

/// One NFS mount parsed from `nfsstat -m`.
struct NFSSessionInfo: Identifiable, Equatable, Sendable {
    let id: String
    let mountPoint: String
    let server: String?
    let exportPath: String?
    let version: String?
    let security: String?
    let isHard: Bool?

    var usesSystemAuth: Bool {
        security == "sys"
    }

    var isLegacyVersion: Bool {
        guard let version, let major = Int(version.split(separator: ".").first ?? "") else {
            return false
        }
        return major < 4
    }
}

struct NetworkSharesFinding: Identifiable, Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case summary
        case smbUnavailable
        case smbLegacyDialect
        case smbSigningOff
        case smbSigningNotDetermined
        case smbEncryptionOff
        case nfsSystemAuth
        case nfsLegacyVersion
        case noShares
    }

    let kind: Kind
    let text: String

    var id: String { "\(kind.rawValue)-\(text)" }
}

struct NetworkSharesReport: Equatable, Sendable {
    let generatedAt: Date
    let networkMounts: [MountEntry]
    let smbSessions: [SMBSessionInfo]
    /// False when `smbutil` returned no parseable data.
    let smbReadable: Bool
    let nfsSessions: [NFSSessionInfo]
    let findings: [NetworkSharesFinding]

    var caveat: String {
        String(
            localized:
                "Read-only view of mounted shares and SMB session metadata. Only mounts visible to this user are listed. Signing and encryption fields describe what the client session reports; no file is opened and no server is contacted."
        )
    }
}

enum SMBSharesParser {
    static func parse(json text: String) -> [SMBSessionInfo]? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
            let data = trimmed.data(using: .utf8),
            let array = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]]
        else { return nil }
        var result: [SMBSessionInfo] = []
        var seen = Set<String>()
        for (index, entry) in array.enumerated() {
            let share = string(entry["share_name"]) ?? "share \(index + 1)"
            var key = share
            var suffix = 1
            while !seen.insert(key).inserted {
                suffix += 1
                key = "\(share) #\(suffix)"
            }
            result.append(
                SMBSessionInfo(
                    id: key,
                    share: share,
                    server: string(entry["SERVER_NAME"]),
                    userID: int(entry["USER_ID"]),
                    version: string(entry["SMB_VERSION"]),
                    signingActive: signingActive(entry),
                    encryptionActive: encryptionActive(entry),
                    encryptionRequired: bool(entry["ENCRYPTION_REQUIRED"])))
        }
        return result
    }

    private static func signingActive(_ entry: [String: Any]) -> Bool? {
        if let flag = bool(entry["SIGNING_ON"]) { return flag }
        guard let raw = entry["SMB_CURR_SIGN_ALGORITHM"] else { return nil }
        if raw is NSNull { return false }
        guard let algorithm = string(raw) else { return nil }
        return algorithm.uppercased() != "OFF"
    }

    private static func encryptionActive(_ entry: [String: Any]) -> String? {
        guard let raw = entry["SMB_CURR_ENCRYPT_ALGORITHM"] else { return nil }
        if raw is NSNull { return "OFF" }
        return string(raw)
    }

    private static func string(_ value: Any?) -> String? {
        guard let text = value as? String else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func int(_ value: Any?) -> Int? {
        if let number = value as? NSNumber { return number.intValue }
        if let text = value as? String { return Int(text) }
        return nil
    }

    private static func bool(_ value: Any?) -> Bool? {
        if let flag = value as? Bool { return flag }
        if let number = value as? NSNumber { return number.boolValue }
        if let text = value as? String {
            switch text.lowercased() {
            case "true", "yes", "1": return true
            case "false", "no", "0": return false
            default: return nil
            }
        }
        return nil
    }
}

enum MountTableParser {
    static func parse(_ text: String) -> [MountEntry] {
        var entries: [MountEntry] = []
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            guard line.hasSuffix(")"), let open = line.lastIndex(of: "(") else { continue }
            let meta = line[line.index(after: open)..<line.index(before: line.endIndex)]
            let body = line[..<open].trimmingCharacters(in: .whitespaces)
            guard let split = body.range(of: " on ", options: .backwards) else { continue }
            let special = String(body[..<split.lowerBound])
            let mountPoint = String(body[split.upperBound...])
            let parts = meta.split(separator: ",").map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            guard let fsType = parts.first, !fsType.isEmpty else { continue }
            let user = parts.first { $0.hasPrefix("mounted by ") }
                .map { String($0.dropFirst("mounted by ".count)) }
            entries.append(
                MountEntry(
                    id: "\(mountPoint)|\(special)", special: special, mountPoint: mountPoint,
                    fsType: fsType, mountedBy: user))
        }
        return entries
    }
}

enum NFSStatParser {
    static func parse(_ text: String) -> [NFSSessionInfo] {
        var result: [NFSSessionInfo] = []
        var mountPoint = ""
        var server: String?
        var exportPath: String?
        var inCurrent = false
        var params: [String: String] = [:]

        func flush() {
            guard !mountPoint.isEmpty else { return }
            let version = params["vers"]
            let hard: Bool? = params["hard"] != nil ? true : (params["soft"] != nil ? false : nil)
            result.append(
                NFSSessionInfo(
                    id: "\(mountPoint)|\(server ?? "")", mountPoint: mountPoint, server: server,
                    exportPath: exportPath, version: version, security: params["sec"], isHard: hard))
        }

        for raw in text.split(whereSeparator: \.isNewline) {
            let line = String(raw)
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if !line.hasPrefix(" "), !line.hasPrefix("\t"),
                let range = trimmed.range(of: " from ")
            {
                flush()
                params = [:]
                inCurrent = false
                mountPoint = String(trimmed[..<range.lowerBound])
                server = nil
                exportPath = nil
                let location = String(trimmed[range.upperBound...])
                if let colon = location.firstIndex(of: ":") {
                    server = String(location[..<colon])
                    exportPath = String(location[location.index(after: colon)...])
                } else {
                    server = location
                }
                continue
            }
            if trimmed.contains("Current mount parameters") {
                inCurrent = true
                continue
            }
            if trimmed.contains("Original mount options") {
                inCurrent = false
                continue
            }
            if inCurrent, trimmed.hasPrefix("NFS parameters:") {
                let list = trimmed.dropFirst("NFS parameters:".count)
                for token in list.split(separator: ",") {
                    let item = token.trimmingCharacters(in: .whitespaces)
                    guard !item.isEmpty else { continue }
                    if let equals = item.firstIndex(of: "=") {
                        params[String(item[..<equals])] = String(item[item.index(after: equals)...])
                    } else {
                        params[item] = "true"
                    }
                }
            }
        }
        flush()
        return result
    }
}

enum NetworkSharesAnalyzer {
    static func report(
        mounts: [MountEntry],
        smbSessions: [SMBSessionInfo]?,
        nfsSessions: [NFSSessionInfo],
        at now: Date = Date()
    ) -> NetworkSharesReport {
        let networkMounts = mounts.filter(\.isNetwork)
        let smb = smbSessions ?? []
        var findings: [NetworkSharesFinding] = []

        findings.append(
            NetworkSharesFinding(
                kind: .summary,
                text: String(
                    format: String(
                        localized:
                            "Network shares mounted: %d. SMB sessions: %d. NFS mounts: %d."),
                    networkMounts.count, smb.count, nfsSessions.count)))

        if smbSessions == nil {
            findings.append(
                NetworkSharesFinding(
                    kind: .smbUnavailable,
                    text: String(
                        localized:
                            "SMB session details were not read: smbutil returned no parseable data, so SMB dialect, signing and encryption are not determined."
                    )))
        }

        for session in smb {
            let label = session.server.map { "\(session.share) (\($0))" } ?? session.share
            if session.isLegacyDialect {
                findings.append(
                    NetworkSharesFinding(
                        kind: .smbLegacyDialect,
                        text: String(
                            format: String(
                                localized:
                                    "SMB share %@ negotiated the legacy SMB1 dialect (%@)."),
                            label, session.version ?? "")))
            }
            if session.signingActive == false {
                findings.append(
                    NetworkSharesFinding(
                        kind: .smbSigningOff,
                        text: String(
                            format: String(localized: "SMB share %@: signing is reported off."),
                            label)))
            } else if session.signingActive == nil {
                findings.append(
                    NetworkSharesFinding(
                        kind: .smbSigningNotDetermined,
                        text: String(
                            format: String(
                                localized:
                                    "SMB share %@: the session did not report a signing state. This is not a finding that signing is off."
                            ), label)))
            }
            if session.encryptionOff {
                findings.append(
                    NetworkSharesFinding(
                        kind: .smbEncryptionOff,
                        text: String(
                            format: String(
                                localized: "SMB share %@: session encryption is reported off."),
                            label)))
            }
        }

        for session in nfsSessions {
            if session.usesSystemAuth {
                findings.append(
                    NetworkSharesFinding(
                        kind: .nfsSystemAuth,
                        text: String(
                            format: String(
                                localized:
                                    "NFS mount %@ uses AUTH_SYS (sec=sys): access relies on the client user ID and server-side policy."
                            ), session.mountPoint)))
            }
            if session.isLegacyVersion, let version = session.version {
                findings.append(
                    NetworkSharesFinding(
                        kind: .nfsLegacyVersion,
                        text: String(
                            format: String(
                                localized:
                                    "NFS mount %@ uses NFS version %@; NFSv4 or later is preferred when the server supports it."
                            ), session.mountPoint, version)))
            }
        }

        if networkMounts.isEmpty && smb.isEmpty && nfsSessions.isEmpty && smbSessions != nil {
            findings.append(
                NetworkSharesFinding(
                    kind: .noShares,
                    text: String(
                        localized: "No network file share is mounted for this user.")))
        }

        return NetworkSharesReport(
            generatedAt: now, networkMounts: networkMounts, smbSessions: smb,
            smbReadable: smbSessions != nil, nfsSessions: nfsSessions, findings: findings)
    }
}
