import Foundation

/// One row of `systemextensionsctl list`.
struct SystemExtensionInfo: Identifiable, Equatable, Sendable {
    enum Category: String, Equatable, Sendable {
        case network
        case endpointSecurity
        case driver
        case other
    }

    enum ActivationState: String, Equatable, Sendable {
        case enabled
        case disabled
        case unknown
    }

    let id: String
    let category: Category
    let teamID: String
    let bundleID: String
    let version: String
    let name: String
    let state: ActivationState

    var isApple: Bool { bundleID.hasPrefix("com.apple.") }
    var isThirdParty: Bool { !isApple }
}

enum SystemExtensionsParser {
    /// Parses the tab-separated output of `systemextensionsctl list`. Returns
    /// nil when the output has no listing at all.
    static func parse(_ text: String) -> [SystemExtensionInfo]? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var result: [SystemExtensionInfo] = []
        var category = SystemExtensionInfo.Category.other
        var sawListing = false

        for rawLine in trimmed.split(whereSeparator: \.isNewline) {
            let line = String(rawLine)
            let trimmedLine = line.trimmingCharacters(in: .whitespaces)
            if trimmedLine.hasSuffix("extension(s)") {
                sawListing = true
                continue
            }
            if trimmedLine.hasPrefix("--- ") {
                sawListing = true
                let identifier = trimmedLine.dropFirst(4).split(separator: " ").first.map(String.init) ?? ""
                if identifier.contains("network_extension") {
                    category = .network
                } else if identifier.contains("endpoint_security") {
                    category = .endpointSecurity
                } else if identifier.contains("driver_extension") {
                    category = .driver
                } else {
                    category = .other
                }
                continue
            }
            let parts = line.split(separator: "\t", omittingEmptySubsequences: false).map {
                $0.trimmingCharacters(in: .whitespaces)
            }
            guard parts.count >= 6, parts[0] != "enabled" else { continue }
            let teamID = parts[2]
            let bundleField = parts[3]
            guard let paren = bundleField.firstIndex(of: "("), bundleField.hasSuffix(")"),
                paren > bundleField.startIndex
            else { continue }
            let bundleID = String(bundleField[..<paren]).trimmingCharacters(in: .whitespaces)
            let version = String(
                bundleField[bundleField.index(after: paren)..<bundleField.index(before: bundleField.endIndex)])
            guard !bundleID.isEmpty else { continue }
            let name = parts[4].isEmpty ? bundleID : parts[4]
            let stateText = parts[5].lowercased()
            let state: SystemExtensionInfo.ActivationState =
                stateText.contains("disabled")
                ? .disabled : (stateText.contains("enabled") ? .enabled : .unknown)
            result.append(
                SystemExtensionInfo(
                    id: "\(bundleID)|\(teamID)", category: category, teamID: teamID,
                    bundleID: bundleID, version: version, name: name, state: state))
        }
        return sawListing ? result : nil
    }
}

struct SystemExtensionsFinding: Identifiable, Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case summary
        case unreadable
        case networkExtensions
        case endpointExtensions
        case disabledExtensions
        case noneThirdParty
    }

    let kind: Kind
    let text: String

    var id: String { "\(kind.rawValue)-\(text)" }
}

struct SystemExtensionsReport: Equatable, Sendable {
    let generatedAt: Date
    let extensions: [SystemExtensionInfo]
    let readable: Bool
    let findings: [SystemExtensionsFinding]

    var thirdParty: [SystemExtensionInfo] { extensions.filter(\.isThirdParty) }
    var networkCount: Int { extensions.filter { $0.category == .network }.count }
    var endpointCount: Int { extensions.filter { $0.category == .endpointSecurity }.count }

    var caveat: String {
        String(
            localized:
                "systemextensionsctl lists installed system extensions and their activation state. It does not show which traffic is filtered, which servers are used, or whether a VPN is connected."
        )
    }
}

enum SystemExtensionsAnalyzer {
    static func report(
        extensions: [SystemExtensionInfo]?,
        at now: Date = Date()
    ) -> SystemExtensionsReport {
        let list = extensions ?? []
        let third = list.filter(\.isThirdParty)
        let network = list.filter { $0.category == .network }
        let endpoint = list.filter { $0.category == .endpointSecurity }
        var findings: [SystemExtensionsFinding] = []

        if extensions == nil {
            findings.append(
                SystemExtensionsFinding(
                    kind: .unreadable,
                    text: String(
                        localized:
                            "System extensions could not be listed with systemextensionsctl. This is not a finding that none are installed."
                    )))
        } else {
            findings.append(
                SystemExtensionsFinding(
                    kind: .summary,
                    text: String(
                        format: String(
                            localized:
                                "System extensions listed: %d (%d third-party). Network extensions: %d. Endpoint security extensions: %d."
                        ), list.count, third.count, network.count, endpoint.count)))

            if !network.isEmpty {
                findings.append(
                    SystemExtensionsFinding(
                        kind: .networkExtensions,
                        text: String(
                            format: String(
                                localized:
                                    "Third-party network extensions are installed: %@. Network extensions can inspect or route traffic by design; this lists installed extensions and does not show that traffic passes through them."
                            ), network.map(\.name).joined(separator: ", "))))
            }
            if !endpoint.isEmpty {
                findings.append(
                    SystemExtensionsFinding(
                        kind: .endpointExtensions,
                        text: String(
                            format: String(
                                localized:
                                    "Third-party endpoint security extensions are installed: %@. They can observe process and file events as allowed by macOS."
                            ), endpoint.map(\.name).joined(separator: ", "))))
            }
            let disabled = third.filter { $0.state == .disabled }
            if !disabled.isEmpty {
                findings.append(
                    SystemExtensionsFinding(
                        kind: .disabledExtensions,
                        text: String(
                            format: String(
                                localized:
                                    "Installed but not activated: %@. A disabled extension is not active."),
                            disabled.map(\.name).joined(separator: ", "))))
            }
            if third.isEmpty {
                findings.append(
                    SystemExtensionsFinding(
                        kind: .noneThirdParty,
                        text: String(
                            localized:
                                "No third-party system extensions are listed. Apple's own extensions are not counted."
                        )))
            }
        }

        return SystemExtensionsReport(
            generatedAt: now, extensions: list, readable: extensions != nil, findings: findings)
    }
}
