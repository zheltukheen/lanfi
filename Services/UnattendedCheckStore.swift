import Foundation
import Security

/// G35 persistence: profiles, delivery settings and the recorded runs live in
/// one JSON file; the two secrets live in the Keychain.
struct UnattendedCheckSnapshot: Codable, Equatable, Sendable {
    var profiles: [ConnectivityCheckProfile]
    var delivery: AlertDeliverySettings
    var runs: [ConnectivityCheckRun]

    init(
        profiles: [ConnectivityCheckProfile] = [.default],
        delivery: AlertDeliverySettings = AlertDeliverySettings(),
        runs: [ConnectivityCheckRun] = []
    ) {
        self.profiles = profiles
        self.delivery = delivery
        self.runs = runs
    }

    static let empty = UnattendedCheckSnapshot()
}

final class UnattendedCheckStore {
    private let file: LocalJSONFile<UnattendedCheckSnapshot>
    private let retention: TimeInterval
    private let maximumRuns: Int

    init(
        directory: URL? = nil,
        retention: TimeInterval = 30 * 24 * 60 * 60,
        maximumRuns: Int = 1_000
    ) {
        file = LocalJSONFile(
            url: LanFiPaths.support(override: directory).appendingPathComponent(
                "unattended-checks.json"))
        self.retention = retention
        self.maximumRuns = max(100, maximumRuns)
    }

    func load(now: Date = Date()) -> UnattendedCheckSnapshot {
        guard let snapshot = file.load() else { return .empty }
        return trim(snapshot, now: now)
    }

    func save(_ snapshot: UnattendedCheckSnapshot, now: Date = Date()) {
        file.save(trim(snapshot, now: now))
    }

    func clear() {
        file.clear()
    }

    private func trim(_ snapshot: UnattendedCheckSnapshot, now: Date) -> UnattendedCheckSnapshot {
        let cutoff = now.addingTimeInterval(-retention)
        var runs = snapshot.runs.filter { $0.startedAt >= cutoff }
        if runs.count > maximumRuns {
            runs = Array(runs.suffix(maximumRuns))
        }
        var trimmed = snapshot
        trimmed.runs = runs
        return trimmed
    }
}

/// The webhook URL can embed a token and the SMTP password is a password, so
/// both are stored under one Keychain service with one account per value.
/// The protocol lets a test use an in-memory store instead of the login
/// Keychain.
protocol SecretStoring: Sendable {
    func value(for account: String) -> String?
    func save(_ value: String, for account: String)
    func delete(for account: String)
}

struct KeychainSecretStore: SecretStoring {
    func value(for account: String) -> String? {
        UnattendedCheckKeychain.value(for: account)
    }

    func save(_ value: String, for account: String) {
        UnattendedCheckKeychain.save(value, for: account)
    }

    func delete(for account: String) {
        UnattendedCheckKeychain.delete(for: account)
    }
}

enum UnattendedCheckKeychain {
    static let webhookURLAccount = "webhook-url"
    static let smtpPasswordAccount = "smtp-password"
    private static let service = "ru.zheltukheen.LanFi.UnattendedChecks"

    static func save(_ value: String, for account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
        guard !value.isEmpty else { return }
        var attributes = query
        attributes[kSecValueData as String] = Data(value.utf8)
        SecItemAdd(attributes as CFDictionary, nil)
    }

    static func value(for account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
            let data = result as? Data
        else { return nil }
        return String(decoding: data, as: UTF8.self)
    }

    static func delete(for account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}
