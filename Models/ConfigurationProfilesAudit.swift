import Foundation

/// One installed configuration profile as reported by
/// `system_profiler SPConfigurationProfileDataType -json`.
struct ConfigurationProfileInfo: Identifiable, Equatable, Sendable {
    let id: String
    let name: String
    let organization: String?
    let identifier: String?
    let installSource: String?
    let verificationState: String?
    let removalDisallowed: Bool
    let payloadTypes: [String]

    var networkPayloadTypes: [String] {
        payloadTypes.filter(ConfigurationProfilesParser.isNetworkPayload)
    }
}

struct ConfigurationProfilesFinding: Identifiable, Equatable, Sendable {
    enum Kind: String, Equatable, Sendable {
        case summary
        case unreadable
        case noProfiles
        case networkProfile
        case removalDisallowed
    }

    let kind: Kind
    let text: String

    var id: String { "\(kind.rawValue)-\(text)" }
}

struct ConfigurationProfilesReport: Equatable, Sendable {
    let generatedAt: Date
    let profiles: [ConfigurationProfileInfo]
    let readable: Bool
    let findings: [ConfigurationProfilesFinding]

    var networkProfileCount: Int {
        profiles.filter { !$0.networkPayloadTypes.isEmpty }.count
    }

    var caveat: String {
        String(
            localized:
                "system_profiler lists profiles and the payload types they claim. It does not validate a profile's signature or show whether a payload is in force for the current network."
        )
    }
}

enum ConfigurationProfilesParser {
    static func isNetworkPayload(_ type: String) -> Bool {
        let known: Set<String> = [
            "com.apple.dnsSettings.managed",
            "com.apple.configuration.network.dns-settings",
            "com.apple.wifi.managed",
            "com.apple.proxy",
            "com.apple.webcontent-filter",
            "com.apple.vpn.managed",
            "com.apple.applicationaccess",
        ]
        if known.contains(type) { return true }
        return type.hasPrefix("com.apple.security.")
            || type.hasPrefix("com.apple.configuration.network.")
    }

    /// Returns nil when the output is not a profile listing at all.
    static func parse(_ text: String) -> [ConfigurationProfileInfo]? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
            let data = trimmed.data(using: .utf8),
            let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let groups = root["SPConfigurationProfileDataType"] as? [[String: Any]]
        else { return nil }

        var profiles: [ConfigurationProfileInfo] = []
        for group in groups {
            let items = group["_items"] as? [[String: Any]] ?? []
            for item in items {
                guard
                    let identifier = string(item["spconfigprofile_profile_identifier"])
                        ?? string(item["spconfigprofile_profile_uuid"])
                        ?? string(item["_name"])
                else { continue }
                let name = string(item["_name"]) ?? identifier
                let payloads = item["_items"] as? [[String: Any]] ?? []
                let payloadTypes = payloads.compactMap { string($0["_name"]) }
                profiles.append(
                    ConfigurationProfileInfo(
                        id: identifier,
                        name: name,
                        organization: string(item["spconfigprofile_organization"]),
                        identifier: string(item["spconfigprofile_profile_identifier"]),
                        installSource: string(item["spconfigprofile_install_source"]),
                        verificationState: string(item["spconfigprofile_verification_state"]),
                        removalDisallowed: bool(item["spconfigprofile_RemovalDisallowed"]),
                        payloadTypes: payloadTypes))
            }
        }
        return profiles
    }

    private static func string(_ value: Any?) -> String? {
        guard let text = value as? String else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    private static func bool(_ value: Any?) -> Bool {
        if let flag = value as? Bool { return flag }
        if let number = value as? NSNumber { return number.boolValue }
        if let text = value as? String {
            let lower = text.lowercased()
            return lower == "yes" || lower == "true" || lower == "1"
        }
        return false
    }
}

enum ConfigurationProfilesAnalyzer {
    static func report(
        profiles: [ConfigurationProfileInfo]?,
        at now: Date = Date()
    ) -> ConfigurationProfilesReport {
        let list = profiles ?? []
        var findings: [ConfigurationProfilesFinding] = []

        guard let profiles else {
            findings.append(
                ConfigurationProfilesFinding(
                    kind: .unreadable,
                    text: String(
                        localized:
                            "Configuration profiles could not be read with system_profiler. This is not a finding that none are installed."
                    )))
            return ConfigurationProfilesReport(
                generatedAt: now, profiles: [], readable: false, findings: findings)
        }

        let networkCount = list.filter { !$0.networkPayloadTypes.isEmpty }.count
        findings.append(
            ConfigurationProfilesFinding(
                kind: .summary,
                text: String(
                    format: String(
                        localized:
                            "Configuration profiles installed: %d. Profiles that set network or security policy: %d."
                    ), list.count, networkCount)))

        if list.isEmpty {
            findings.append(
                ConfigurationProfilesFinding(
                    kind: .noProfiles,
                    text: String(
                        localized:
                            "No configuration profiles are installed. This covers the user and device profiles that system_profiler reports."
                    )))
        }

        for profile in list {
            let networkTypes = profile.networkPayloadTypes
            if !networkTypes.isEmpty {
                let org = profile.organization ?? String(localized: "organization not reported")
                let verification =
                    profile.verificationState ?? String(localized: "not reported")
                findings.append(
                    ConfigurationProfilesFinding(
                        kind: .networkProfile,
                        text: String(
                            format: String(
                                localized:
                                    "Profile %@ from %@ sets network or security payloads: %@. Verification state reported by macOS: %@."
                            ), profile.name, org, networkTypes.joined(separator: ", "),
                            verification)))
            }
            if profile.removalDisallowed {
                let org = profile.organization ?? String(localized: "organization not reported")
                findings.append(
                    ConfigurationProfilesFinding(
                        kind: .removalDisallowed,
                        text: String(
                            format: String(
                                localized:
                                    "Profile %@ from %@ cannot be removed from System Settings without its removal password or MDM."
                            ), profile.name, org)))
            }
        }

        return ConfigurationProfilesReport(
            generatedAt: now, profiles: list, readable: true, findings: findings)
    }
}
