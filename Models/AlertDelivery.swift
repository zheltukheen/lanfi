import Foundation

/// G35 — the delivery half of a scheduled check: what a webhook or an email
/// carries, how a burst is batched, and how a failed send is retried.
///
/// These values are pure; the service owns the network transports.

enum AlertDeliveryEvent: String, Codable, Sendable {
    case checkFailed
    case checkRecovered
    case test

    var title: String {
        switch self {
        case .checkFailed: return String(localized: "Check failed")
        case .checkRecovered: return String(localized: "Check recovered")
        case .test: return String(localized: "Test delivery")
        }
    }
}

/// One outbound alert. Payloads carry the event, the metric and the timestamp,
/// never a full scan.
struct AlertDeliveryPayload: Codable, Equatable, Sendable {
    var event: AlertDeliveryEvent
    var profile: String
    var verdict: String
    var failedChecks: [String]
    var latencyMilliseconds: Int?
    var occurredAt: Date
    var detail: String

    init(event: AlertDeliveryEvent, run: ConnectivityCheckRun) {
        self.event = event
        self.profile = run.profileName
        self.verdict = run.verdict.title
        self.failedChecks = run.failedKinds.map(\.title)
        self.latencyMilliseconds = run.latencyMilliseconds
        self.occurredAt = run.finishedAt
        self.detail = run.summary
    }

    init(
        event: AlertDeliveryEvent, profile: String, verdict: String,
        failedChecks: [String], latencyMilliseconds: Int?, occurredAt: Date, detail: String
    ) {
        self.event = event
        self.profile = profile
        self.verdict = verdict
        self.failedChecks = failedChecks
        self.latencyMilliseconds = latencyMilliseconds
        self.occurredAt = occurredAt
        self.detail = detail
    }

    static func test(profile: ConnectivityCheckProfile, at: Date = Date()) -> AlertDeliveryPayload {
        AlertDeliveryPayload(
            event: .test,
            profile: profile.name,
            verdict: String(localized: "Test"),
            failedChecks: [],
            latencyMilliseconds: nil,
            occurredAt: at,
            detail: String(localized: "This is a test alert from LanFi. No check failed.")
        )
    }

    /// Human line shared by the Slack text and the email subject.
    var message: String {
        var line = "\(event.title) · \(profile) · \(verdict)"
        if !failedChecks.isEmpty {
            line += ": " + failedChecks.joined(separator: ", ")
        }
        if let latencyMilliseconds {
            line += String(
                format: String(localized: " · %lld ms"), latencyMilliseconds)
        }
        return line
    }

    /// Merges a burst into one payload: the newest event wins, failed checks
    /// are unioned, and the slowest latency is kept.
    func merged(with other: AlertDeliveryPayload) -> AlertDeliveryPayload {
        let later = other.occurredAt >= occurredAt ? other : self
        let earlier = other.occurredAt >= occurredAt ? self : other
        var checks = earlier.failedChecks
        for check in later.failedChecks where !checks.contains(check) {
            checks.append(check)
        }
        let latencies = [earlier.latencyMilliseconds, later.latencyMilliseconds].compactMap { $0 }
        let details = [earlier.detail, later.detail].filter { !$0.isEmpty }
        return AlertDeliveryPayload(
            event: later.event,
            profile: later.profile,
            verdict: later.verdict,
            failedChecks: checks,
            latencyMilliseconds: latencies.max(),
            occurredAt: later.occurredAt,
            detail: Array(Set(details)).sorted().joined(separator: " / ")
        )
    }
}

enum WebhookFormat: String, Codable, CaseIterable, Identifiable, Sendable {
    case generic
    case slack
    case teams

    var id: String { rawValue }

    var title: String {
        switch self {
        case .generic: return String(localized: "Generic JSON")
        case .slack: return "Slack"
        case .teams: return "Microsoft Teams"
        }
    }
}

enum WebhookRequestError: Error, Equatable, LocalizedError {
    case invalidURL
    case unsupportedScheme

    var errorDescription: String? {
        switch self {
        case .invalidURL: return String(localized: "The webhook URL is not valid.")
        case .unsupportedScheme:
            return String(localized: "The webhook URL must start with http:// or https://.")
        }
    }
}

enum WebhookRequestBuilder {
    /// Slack and Teams both reject a body that is not their own shape, so the
    /// format decides the JSON and the generic shape stays stable for scripts.
    static func body(format: WebhookFormat, payload: AlertDeliveryPayload) throws -> Data {
        switch format {
        case .generic:
            let encoder = JSONEncoder()
            encoder.dateEncodingStrategy = .iso8601
            encoder.outputFormatting = [.sortedKeys]
            return try encoder.encode(payload)
        case .slack:
            return try JSONSerialization.data(
                withJSONObject: ["text": payload.message], options: [.sortedKeys])
        case .teams:
            let card: [String: Any] = [
                "@type": "MessageCard",
                "@context": "http://schema.org/extensions",
                "summary": payload.message,
                "themeColor": payload.event == .checkFailed ? "D13438" : "107C10",
                "sections": [
                    [
                        "activityTitle": payload.event.title,
                        "activitySubtitle": payload.profile,
                        "text": payload.detail,
                        "facts": [
                            ["name": "Verdict", "value": payload.verdict],
                            [
                                "name": "Failed",
                                "value": payload.failedChecks.isEmpty
                                    ? "—" : payload.failedChecks.joined(separator: ", "),
                            ],
                        ],
                    ]
                ],
            ]
            return try JSONSerialization.data(withJSONObject: card, options: [.sortedKeys])
        }
    }

    static func request(
        urlString: String, format: WebhookFormat, payload: AlertDeliveryPayload
    ) throws -> URLRequest {
        let trimmed = urlString.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let url = URL(string: trimmed), url.host != nil else {
            throw WebhookRequestError.invalidURL
        }
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            throw WebhookRequestError.unsupportedScheme
        }
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("LanFi", forHTTPHeaderField: "User-Agent")
        request.httpBody = try body(format: format, payload: payload)
        return request
    }
}

/// Exponential backoff for a webhook or email that answered with an error.
struct DeliveryRetryPolicy: Equatable, Sendable {
    var maximumAttempts: Int = 3
    var baseDelaySeconds: TimeInterval = 2
    var multiplier: Double = 2

    /// The wait before the next attempt, or nil when the attempts are spent.
    /// `attempt` is the 1-based number of the attempt that just failed.
    func delay(afterAttempt attempt: Int) -> TimeInterval? {
        guard attempt >= 1, attempt < maximumAttempts else { return nil }
        return baseDelaySeconds * pow(multiplier, Double(attempt - 1))
    }
}

struct AlertBatchingPolicy: Equatable, Sendable {
    /// Events inside this window become one payload.
    var batchWindow: TimeInterval = 60
    /// After a delivery, nothing else is sent for this long.
    var cooldown: TimeInterval = 15 * 60
}

struct AlertBatch: Equatable, Sendable {
    var payload: AlertDeliveryPayload
    /// How many original events the payload stands for.
    var eventCount: Int
}

/// Collects a burst of alerts and releases at most one payload per window,
/// then nothing until the cooldown has passed.
struct AlertBatcher: Sendable {
    let policy: AlertBatchingPolicy
    private var pending: [AlertDeliveryPayload] = []
    private var windowStart: Date?
    private var lastDeliveredAt: Date?

    init(policy: AlertBatchingPolicy = AlertBatchingPolicy()) {
        self.policy = policy
    }

    var pendingCount: Int { pending.count }

    mutating func enqueue(_ payload: AlertDeliveryPayload) -> AlertBatch? {
        if windowStart == nil { windowStart = payload.occurredAt }
        pending.append(payload)
        return flushIfReady(now: payload.occurredAt)
    }

    /// Called from the service's timer so a quiet burst still leaves after
    /// its window closes.
    mutating func flushIfReady(now: Date) -> AlertBatch? {
        guard let windowStart, !pending.isEmpty else { return nil }
        guard now.timeIntervalSince(windowStart) >= policy.batchWindow else { return nil }
        return deliver(now: now)
    }

    /// The user pressed send now: ignore the window, keep the cooldown.
    mutating func flush(now: Date) -> AlertBatch? {
        deliver(now: now)
    }

    func isCoolingDown(now: Date) -> Bool {
        guard let lastDeliveredAt else { return false }
        return now.timeIntervalSince(lastDeliveredAt) < policy.cooldown
    }

    private mutating func deliver(now: Date) -> AlertBatch? {
        guard !pending.isEmpty else { return nil }
        if isCoolingDown(now: now) { return nil }
        let merged = pending.dropFirst().reduce(pending[0]) { $0.merged(with: $1) }
        let batch = AlertBatch(payload: merged, eventCount: pending.count)
        pending.removeAll()
        windowStart = nil
        lastDeliveredAt = now
        return batch
    }
}

// MARK: - Delivery settings

/// The delivery half of G35. Credentials are deliberately absent: the webhook
/// URL and the SMTP password live in the Keychain, not in the settings file.
struct AlertDeliverySettings: Codable, Equatable, Sendable {
    var webhookEnabled = false
    var webhookFormat: WebhookFormat = .generic
    var emailEnabled = false
    var emailHost = ""
    var emailPort = 587
    var emailUsername = ""
    var emailFrom = ""
    var emailTo = ""
    var notifyOnFailure = true
    var notifyOnRecovery = true
    var batchWindowSeconds = 60
    var cooldownMinutes = 15

    var batchingPolicy: AlertBatchingPolicy {
        AlertBatchingPolicy(
            batchWindow: TimeInterval(max(0, batchWindowSeconds)),
            cooldown: TimeInterval(max(0, cooldownMinutes)) * 60)
    }

    var emailRecipients: [String] {
        emailTo
            .split(whereSeparator: { $0 == "," || $0 == ";" || $0.isWhitespace })
            .map { String($0).trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    var hasEmailFields: Bool {
        !emailHost.isEmpty && !emailFrom.isEmpty && !emailRecipients.isEmpty
    }
}

// MARK: - Email

struct EmailConfiguration: Equatable, Sendable {
    var host: String
    var port: Int = 587
    var username: String
    var password: String
    var from: String
    var recipients: [String]

    enum ValidationError: Error, Equatable {
        case missingHost
        case invalidPort
        case invalidSender
        case invalidRecipient
    }

    func validate() throws {
        guard !host.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ValidationError.missingHost
        }
        guard (1...65_535).contains(port) else { throw ValidationError.invalidPort }
        guard Self.looksLikeAddress(from) else { throw ValidationError.invalidSender }
        guard !recipients.isEmpty, recipients.allSatisfy(Self.looksLikeAddress) else {
            throw ValidationError.invalidRecipient
        }
    }

    static func looksLikeAddress(_ value: String) -> Bool {
        // A header value with a line break would become a second SMTP header.
        guard
            !value.contains(where: { $0.isWhitespace || $0.isNewline }),
            value.unicodeScalars.allSatisfy({ !CharacterSet.controlCharacters.contains($0) })
        else { return false }
        let parts = value.split(separator: "@", omittingEmptySubsequences: false)
        return parts.count == 2 && !parts[0].isEmpty && parts[1].contains(".")
    }
}

struct EmailMessage: Equatable, Sendable {
    var subject: String
    var body: String

    /// A small RFC 5322 message: UTF-8 subject as an encoded word, plain-text
    /// body, CRLF line endings so SMTP dot-stuffing sees real lines.
    func mimeData(from sender: String, recipients: [String], date: Date = Date()) -> Data {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "EEE, d MMM yyyy HH:mm:ss Z"
        let encodedSubject = "=?UTF-8?B?\(Data(subject.utf8).base64EncodedString())?="
        let headers = [
            "From: \(Self.header(sender))",
            "To: \(recipients.map(Self.header).joined(separator: ", "))",
            "Subject: \(encodedSubject)",
            "Date: \(formatter.string(from: date))",
            "MIME-Version: 1.0",
            "Content-Type: text/plain; charset=UTF-8",
            "Content-Transfer-Encoding: 8bit",
        ]
        let text =
            headers.joined(separator: "\r\n") + "\r\n\r\n"
            + body.replacingOccurrences(of: "\n", with: "\r\n") + "\r\n"
        return Data(text.utf8)
    }

    /// A header value cannot contain a line break, or it becomes a second
    /// header (Bcc, for instance).
    static func header(_ value: String) -> String {
        value.replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
    }
}

/// Injected so tests use a fake and never open a socket.
protocol EmailTransport: Sendable {
    func send(_ message: EmailMessage, configuration: EmailConfiguration) async throws
}

enum EmailTransportError: Error, Equatable, LocalizedError {
    case invalidConfiguration
    case rejected(String)

    var errorDescription: String? {
        switch self {
        case .invalidConfiguration: return String(localized: "The email settings are incomplete.")
        case .rejected(let message): return message
        }
    }
}
