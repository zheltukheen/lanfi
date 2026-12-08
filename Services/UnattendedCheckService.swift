import Foundation
import LanFiCore

/// G35 — runs the scheduled connectivity checks, records one pass/fail row per
/// run, and delivers a failure (or recovery) to a webhook and/or email.
///
/// There is one monitoring loop here, not a third timer: the same 30 s tick
/// decides which profiles are due, flushes a batched alert and never overlaps
/// a run. The probes are injected, so a test drives the whole loop without a
/// network.
@MainActor
final class UnattendedCheckService: ObservableObject {
    @Published private(set) var profiles: [ConnectivityCheckProfile] = []
    @Published private(set) var runs: [ConnectivityCheckRun] = []
    @Published private(set) var delivery = AlertDeliverySettings()
    @Published private(set) var isRunning = false
    /// Cached so a view render does not read the Keychain on every keystroke.
    @Published private(set) var hasWebhookURL = false
    @Published private(set) var hasSMTPPassword = false
    /// The last transport answer, shown under the delivery settings. Nil means
    /// the last send succeeded (or nothing was sent yet).
    @Published private(set) var lastDeliveryMessage: String?

    private let store: UnattendedCheckStore
    private let executor: any ConnectivityCheckExecuting
    private let webhookTransport: any WebhookTransport
    private let emailTransport: any EmailTransport
    private let notifier: any UserNotifying
    private let retrySleep: @Sendable (TimeInterval) async -> Void
    private let secrets: any SecretStoring
    private let retryPolicy = DeliveryRetryPolicy()
    private var batcher: AlertBatcher
    private let timer = RepeatingTimer()
    private let maximumRuns = 1_000

    init(
        store: UnattendedCheckStore = UnattendedCheckStore(),
        executor: any ConnectivityCheckExecuting = SystemConnectivityCheckExecutor(),
        webhookTransport: any WebhookTransport = URLSessionWebhookTransport(),
        emailTransport: any EmailTransport = CurlEmailTransport(),
        notifier: any UserNotifying = SystemUserNotifier(),
        secrets: any SecretStoring = KeychainSecretStore(),
        retrySleep: @escaping @Sendable (TimeInterval) async -> Void = { delay in
            try? await Task.sleep(nanoseconds: UInt64(max(0, delay) * 1_000_000_000))
        },
        startAutomatically: Bool = true
    ) {
        self.store = store
        self.executor = executor
        self.webhookTransport = webhookTransport
        self.emailTransport = emailTransport
        self.notifier = notifier
        self.secrets = secrets
        self.retrySleep = retrySleep
        let snapshot = store.load()
        profiles = snapshot.profiles
        runs = snapshot.runs
        delivery = snapshot.delivery
        hasWebhookURL = !(secrets.value(for: UnattendedCheckKeychain.webhookURLAccount) ?? "").isEmpty
        hasSMTPPassword = !(secrets.value(for: UnattendedCheckKeychain.smtpPasswordAccount) ?? "").isEmpty
        batcher = AlertBatcher(policy: snapshot.delivery.batchingPolicy)
        if startAutomatically { start() }
    }

    // MARK: - Lifecycle

    func start() {
        timer.start(interval: 30, tolerance: 0.5, immediately: true) { [weak self] in
            await self?.tick()
        }
    }

    func stop() {
        timer.stop()
    }

    private func tick() async {
        let now = Date()
        for profile in profiles
        where profile.isDue(lastRun: lastRun(for: profile.id)?.startedAt, now: now) {
            await run(profile: profile)
            if Task.isCancelled { return }
        }
        if let batch = batcher.flushIfReady(now: Date()) {
            await send(batch)
        }
    }

    // MARK: - Running

    @discardableResult
    func run(profile: ConnectivityCheckProfile) async -> ConnectivityCheckRun? {
        guard !isRunning else { return nil }
        isRunning = true
        defer { isRunning = false }

        let startedAt = Date()
        var results: [ConnectivityCheckItem] = []
        for kind in profile.normalizedChecks {
            if Task.isCancelled { break }
            results.append(await executor.execute(kind, profile: profile))
        }
        let run = ConnectivityRunBuilder.make(
            profile: profile, results: results, startedAt: startedAt, finishedAt: Date())
        let previous = lastRun(for: profile.id)?.verdict
        runs.append(run)
        if runs.count > maximumRuns {
            runs.removeFirst(runs.count - maximumRuns)
        }
        save()
        await handleTransition(run: run, previous: previous)
        return run
    }

    @discardableResult
    func runNow(profileID: UUID) async -> ConnectivityCheckRun? {
        guard let profile = profiles.first(where: { $0.id == profileID }) else { return nil }
        return await run(profile: profile)
    }

    /// One alert per state change: failed after anything else, and recovered
    /// only after a failure. A first successful run is not a recovery.
    private func handleTransition(
        run: ConnectivityCheckRun, previous: ConnectivityRunVerdict?
    ) async {
        let event: AlertDeliveryEvent?
        if run.verdict == .failed, previous != .failed {
            event = .checkFailed
        } else if run.verdict == .passed, previous == .failed {
            event = .checkRecovered
        } else {
            event = nil
        }
        guard let event else { return }

        // The monitor timeline and the combined report read the same stream.
        SecurityEvent.post(
            .connectivityCheck, subject: run.profileName, detail: run.summary)
        await notifier.notify(
            title: "LanFi · \(event.title)", body: run.summary)

        let wanted =
            (event == .checkFailed && delivery.notifyOnFailure)
            || (event == .checkRecovered && delivery.notifyOnRecovery)
        guard wanted else { return }
        if let batch = batcher.enqueue(AlertDeliveryPayload(event: event, run: run)) {
            await send(batch)
        }
    }

    // MARK: - Delivery

    /// Sends a test through every enabled channel, ignoring the batch window
    /// and the cooldown, and reports whether anything was configured.
    @discardableResult
    func sendTest(profile: ConnectivityCheckProfile) async -> Bool {
        guard delivery.webhookEnabled || delivery.emailEnabled else {
            lastDeliveryMessage = String(localized: "Enable a webhook or email first.")
            return false
        }
        lastDeliveryMessage = nil
        await send(AlertBatch(payload: .test(profile: profile), eventCount: 1))
        return lastDeliveryMessage == nil
    }

    private func send(_ batch: AlertBatch) async {
        var messages: [String] = []
        if delivery.webhookEnabled {
            if let url = secrets.value(for: UnattendedCheckKeychain.webhookURLAccount), !url.isEmpty {
                do {
                    let request = try WebhookRequestBuilder.request(
                        urlString: url, format: delivery.webhookFormat, payload: batch.payload)
                    if let message = await deliverWebhook(request) {
                        messages.append(message)
                    }
                } catch {
                    messages.append(error.localizedDescription)
                }
            } else {
                messages.append(String(localized: "No webhook URL is stored."))
            }
        }
        if delivery.emailEnabled {
            let password =
                secrets.value(for: UnattendedCheckKeychain.smtpPasswordAccount) ?? ""
            let configuration = EmailConfiguration(
                host: delivery.emailHost,
                port: delivery.emailPort,
                username: delivery.emailUsername,
                password: password,
                from: delivery.emailFrom,
                recipients: delivery.emailRecipients)
            let message = EmailMessage(
                subject: batch.payload.message, body: emailBody(batch.payload))
            do {
                try await deliverEmail(message, configuration: configuration)
            } catch {
                messages.append(error.localizedDescription)
            }
        }
        lastDeliveryMessage = messages.isEmpty ? nil : messages.joined(separator: " · ")
    }

    /// Returns the error to surface, nil on success. A 5xx or a timeout is
    /// retried with backoff; a 4xx is not.
    private func deliverWebhook(_ request: URLRequest) async -> String? {
        var attempt = 1
        while true {
            let result = await webhookTransport.post(request)
            switch result {
            case .delivered:
                return nil
            case .permanent(let message):
                return message
            case .retryable(let message):
                guard let delay = retryPolicy.delay(afterAttempt: attempt) else {
                    return message
                }
                await retrySleep(delay)
                attempt += 1
            }
        }
    }

    private func deliverEmail(
        _ message: EmailMessage, configuration: EmailConfiguration
    ) async throws {
        var attempt = 1
        while true {
            do {
                try await emailTransport.send(message, configuration: configuration)
                return
            } catch EmailTransportError.invalidConfiguration {
                throw EmailTransportError.invalidConfiguration
            } catch {
                guard let delay = retryPolicy.delay(afterAttempt: attempt) else { throw error }
                await retrySleep(delay)
                attempt += 1
            }
        }
    }

    private func emailBody(_ payload: AlertDeliveryPayload) -> String {
        let formatter = ISO8601DateFormatter()
        return [
            payload.message,
            "",
            payload.detail,
            formatter.string(from: payload.occurredAt),
        ].joined(separator: "\n")
    }

    // MARK: - Editing

    func lastRun(for profileID: UUID) -> ConnectivityCheckRun? {
        runs.filter { $0.profileID == profileID }.max { $0.startedAt < $1.startedAt }
    }

    func trend(for profileID: UUID, since: Date? = nil) -> ConnectivityRunTrend? {
        ConnectivityRunTrend.make(runs: runs, profileID: profileID, since: since)
    }

    func recentRuns(limit: Int = 20) -> [ConnectivityCheckRun] {
        Array(runs.sorted { $0.startedAt > $1.startedAt }.prefix(max(0, limit)))
    }

    @discardableResult
    func addProfile() -> ConnectivityCheckProfile {
        let profile = ConnectivityCheckProfile(
            name: String(format: String(localized: "Check %lld"), profiles.count + 1))
        profiles.append(profile)
        save()
        return profile
    }

    func update(_ profile: ConnectivityCheckProfile) {
        if let index = profiles.firstIndex(where: { $0.id == profile.id }) {
            profiles[index] = profile
        } else {
            profiles.append(profile)
        }
        save()
    }

    func removeProfile(id: UUID) {
        profiles.removeAll { $0.id == id }
        runs.removeAll { $0.profileID == id }
        save()
    }

    /// Nil leaves a secret untouched, an empty string deletes it, and a value
    /// replaces it. The settings file never holds either secret.
    func saveDelivery(
        _ settings: AlertDeliverySettings, webhookURL: String? = nil,
        smtpPassword: String? = nil
    ) {
        delivery = settings
        batcher = AlertBatcher(policy: settings.batchingPolicy)
        if let webhookURL {
            secrets.save(webhookURL, for: UnattendedCheckKeychain.webhookURLAccount)
        }
        if let smtpPassword {
            secrets.save(smtpPassword, for: UnattendedCheckKeychain.smtpPasswordAccount)
        }
        hasWebhookURL = !(secrets.value(for: UnattendedCheckKeychain.webhookURLAccount) ?? "").isEmpty
        hasSMTPPassword = !(secrets.value(for: UnattendedCheckKeychain.smtpPasswordAccount) ?? "").isEmpty
        save()
    }

    func clearRuns() {
        runs.removeAll()
        save()
    }

    private func save() {
        store.save(
            UnattendedCheckSnapshot(profiles: profiles, delivery: delivery, runs: runs))
    }
}
