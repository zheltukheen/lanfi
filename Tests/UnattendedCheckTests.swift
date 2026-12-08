import XCTest

final class UnattendedCheckTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 10_000)

    private func item(
        _ kind: ConnectivityCheckKind,
        _ outcome: ConnectivityCheckOutcome,
        detail: String = "ok",
        latency: Int? = nil
    ) -> ConnectivityCheckItem {
        ConnectivityCheckItem(
            kind: kind, outcome: outcome, detail: detail, latencyMilliseconds: latency)
    }

    private func payload(
        event: AlertDeliveryEvent = .checkFailed,
        at date: Date,
        failed: [String] = ["DNS"]
    ) -> AlertDeliveryPayload {
        AlertDeliveryPayload(
            event: event, profile: "Home", verdict: "Failed", failedChecks: failed,
            latencyMilliseconds: 120, occurredAt: date, detail: "DNS failed")
    }

    // MARK: - Verdict and schedule

    func testSkippedProbeDoesNotFailTheRun() {
        XCTAssertEqual(
            ConnectivityRunVerdict(items: [item(.gateway, .passed), item(.dns, .skipped)]),
            .passed)
        XCTAssertEqual(
            ConnectivityRunVerdict(items: [item(.gateway, .passed), item(.dns, .failed)]),
            .failed)
        XCTAssertEqual(
            ConnectivityRunVerdict(items: [item(.gateway, .skipped), item(.dns, .skipped)]),
            .skipped)
    }

    func testScheduleArithmetic() {
        let profile = ConnectivityCheckProfile(intervalMinutes: 15)
        let last = start
        XCTAssertTrue(profile.isDue(lastRun: last, now: last.addingTimeInterval(900)))
        XCTAssertFalse(profile.isDue(lastRun: last, now: last.addingTimeInterval(899)))
        XCTAssertTrue(profile.isDue(lastRun: nil, now: last))
        XCTAssertEqual(profile.nextRun(after: last), last.addingTimeInterval(900))

        var disabled = profile
        disabled.enabled = false
        XCTAssertFalse(disabled.isDue(lastRun: nil, now: last))
        XCTAssertNil(disabled.nextRun(after: last))
    }

    func testIntervalIsClampedAndChecksAreDeduplicated() {
        let profile = ConnectivityCheckProfile(
            intervalMinutes: 1, checks: [.http, .http, .dns])
        XCTAssertEqual(profile.clampedInterval, ConnectivityCheckProfile.intervalRange.lowerBound)
        XCTAssertEqual(profile.normalizedChecks, [.http, .dns])
    }

    // MARK: - Run assembly

    func testRunKeepsProfileOrderAndFillsMissingProbesAsSkipped() {
        let profile = ConnectivityCheckProfile(checks: [.http, .gateway])
        let run = ConnectivityRunBuilder.make(
            profile: profile, results: [item(.gateway, .passed)],
            startedAt: start, finishedAt: start.addingTimeInterval(1))
        XCTAssertEqual(run.items.map(\.kind), [.http, .gateway])
        XCTAssertEqual(run.items[0].outcome, .skipped)
        XCTAssertEqual(run.items[1].outcome, .passed)
    }

    func testSilentGatewayIsNotAFailureWhenHTTPPassed() {
        let profile = ConnectivityCheckProfile(checks: [.gateway, .http])
        let run = ConnectivityRunBuilder.make(
            profile: profile,
            results: [
                item(.gateway, .failed, detail: "no ICMP"),
                item(.http, .passed, latency: 40),
            ],
            startedAt: start, finishedAt: start)
        XCTAssertEqual(run.items[0].outcome, .skipped)
        XCTAssertEqual(run.verdict, .passed)
        XCTAssertFalse(run.items[0].detail.isEmpty)
    }

    func testLatencyOverTheLimitFailsTheRun() {
        let profile = ConnectivityCheckProfile(
            checks: [.http], maxLatencyMilliseconds: 100)
        let run = ConnectivityRunBuilder.make(
            profile: profile, results: [item(.http, .passed, latency: 250)],
            startedAt: start, finishedAt: start)
        XCTAssertEqual(run.verdict, .failed)
        XCTAssertEqual(run.failedKinds, [.http])
        XCTAssertTrue(run.items[0].detail.contains("100"))
    }

    func testTwoRunsMakeTwoRecordsAndOneTrend() {
        let profile = ConnectivityCheckProfile(checks: [.http])
        let first = ConnectivityCheckRun(
            profile: profile, items: [item(.http, .failed)],
            startedAt: start, finishedAt: start)
        let second = ConnectivityCheckRun(
            profile: profile, items: [item(.http, .passed)],
            startedAt: start.addingTimeInterval(900), finishedAt: start.addingTimeInterval(900))
        let trend = ConnectivityRunTrend.make(runs: [first, second], profileID: profile.id)
        XCTAssertEqual(trend?.points.count, 2)
        XCTAssertEqual(trend?.passRate, 0.5)
        XCTAssertNil(
            ConnectivityRunTrend.make(
                runs: [first], profileID: profile.id,
                since: start.addingTimeInterval(1)))
    }

    func testLatencyThresholdOnlyFailsAProbeThatRan() {
        let profile = ConnectivityCheckProfile(
            checks: [.gateway, .http], maxLatencyMilliseconds: 100)
        let skippedSlow = ConnectivityRunBuilder.make(
            profile: profile,
            results: [
                item(.gateway, .skipped, latency: 500),
                item(.http, .passed, latency: 20),
            ],
            startedAt: start, finishedAt: start)
        XCTAssertEqual(skippedSlow.verdict, .passed)
        XCTAssertTrue(skippedSlow.failedKinds.isEmpty)

        let slow = ConnectivityRunBuilder.make(
            profile: profile,
            results: [
                item(.gateway, .passed, latency: 5),
                item(.http, .passed, latency: 500),
            ],
            startedAt: start, finishedAt: start)
        XCTAssertEqual(slow.verdict, .failed)
        XCTAssertEqual(slow.failedKinds, [.http])
    }

    // MARK: - Webhook

    func testWebhookRefusesANonHTTPSURL() {
        XCTAssertThrowsError(
            try WebhookRequestBuilder.request(
                urlString: "ftp://example.com/hook", format: .generic, payload: payload(at: start))
        ) { error in
            XCTAssertEqual(error as? WebhookRequestError, .unsupportedScheme)
        }
        XCTAssertThrowsError(
            try WebhookRequestBuilder.request(
                urlString: "not a url", format: .generic, payload: payload(at: start))
        ) { error in
            XCTAssertEqual(error as? WebhookRequestError, .invalidURL)
        }
    }

    func testWebhookBodiesFollowTheirShape() throws {
        let value = payload(at: start)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let generic = try decoder.decode(
            AlertDeliveryPayload.self,
            from: WebhookRequestBuilder.body(format: .generic, payload: value))
        XCTAssertEqual(generic, value)

        let slack = try XCTUnwrap(
            try JSONSerialization.jsonObject(
                with: WebhookRequestBuilder.body(format: .slack, payload: value))
                as? [String: Any])
        XCTAssertEqual(slack["text"] as? String, value.message)

        let teams = try XCTUnwrap(
            try JSONSerialization.jsonObject(
                with: WebhookRequestBuilder.body(format: .teams, payload: value))
                as? [String: Any])
        XCTAssertEqual(teams["@type"] as? String, "MessageCard")
        XCTAssertNotNil(teams["sections"])
    }

    // MARK: - Retry and batching

    func testRetryBackoffStopsAfterTheAttempts() {
        let policy = DeliveryRetryPolicy(
            maximumAttempts: 3, baseDelaySeconds: 2, multiplier: 2)
        XCTAssertEqual(policy.delay(afterAttempt: 1), 2)
        XCTAssertEqual(policy.delay(afterAttempt: 2), 4)
        XCTAssertNil(policy.delay(afterAttempt: 3))
    }

    func testBurstBecomesOnePayloadAndCooldownHoldsTheNext() {
        var batcher = AlertBatcher(
            policy: AlertBatchingPolicy(batchWindow: 60, cooldown: 900))
        XCTAssertNil(batcher.enqueue(payload(at: start, failed: ["DNS"])))
        XCTAssertNil(
            batcher.enqueue(payload(at: start.addingTimeInterval(10), failed: ["HTTP"])))

        let batch = batcher.flushIfReady(now: start.addingTimeInterval(61))
        XCTAssertEqual(batch?.eventCount, 2)
        XCTAssertEqual(batch?.payload.failedChecks, ["DNS", "HTTP"])

        XCTAssertNil(batcher.enqueue(payload(at: start.addingTimeInterval(70))))
        XCTAssertNil(batcher.flushIfReady(now: start.addingTimeInterval(200)))
        XCTAssertNotNil(batcher.flushIfReady(now: start.addingTimeInterval(961)))
    }

    func testMergedPayloadKeepsTheNewestEvent() {
        let failure = payload(event: .checkFailed, at: start)
        let recovery = payload(event: .checkRecovered, at: start.addingTimeInterval(5))
        let merged = failure.merged(with: recovery)
        XCTAssertEqual(merged.event, .checkRecovered)
        XCTAssertEqual(merged.occurredAt, recovery.occurredAt)
    }

    // MARK: - Email

    func testEmailMimeHeadersAndBody() {
        let message = EmailMessage(subject: "Проверка", body: "line one\nline two")
        let text = String(
            decoding: message.mimeData(
                from: "sender@example.com", recipients: ["a@example.com"],
                date: Date(timeIntervalSince1970: 0)),
            as: UTF8.self)
        XCTAssertTrue(text.contains("To: a@example.com"))
        XCTAssertTrue(text.contains("Subject: =?UTF-8?B?"))
        XCTAssertTrue(text.contains("line one\r\nline two"))
        XCTAssertTrue(text.contains("Date: Thu, 1 Jan 1970"))
    }

    func testEmailHeaderInjectionIsFlattened() {
        let text = String(
            decoding: EmailMessage(subject: "Hello", body: "Body").mimeData(
                from: "sender@example.com\r\nBcc: evil@example.com",
                recipients: ["a@example.com\nBcc: evil@example.com"],
                date: Date(timeIntervalSince1970: 0)),
            as: UTF8.self)
        XCTAssertFalse(text.contains("\r\nBcc:"))
        XCTAssertFalse(text.contains("\nBcc:"))
    }

    func testEmailConfigurationValidation() {
        var configuration = EmailConfiguration(
            host: "smtp.example.com", port: 587, username: "u", password: "p",
            from: "from@example.com", recipients: ["to@example.com"])
        XCTAssertNoThrow(try configuration.validate())
        configuration.host = ""
        XCTAssertThrowsError(try configuration.validate()) {
            XCTAssertEqual($0 as? EmailConfiguration.ValidationError, .missingHost)
        }
        configuration.host = "smtp.example.com"
        configuration.recipients = ["not-an-address"]
        XCTAssertThrowsError(try configuration.validate()) {
            XCTAssertEqual($0 as? EmailConfiguration.ValidationError, .invalidRecipient)
        }
    }

    func testEmailAddressWithALineBreakIsRejected() {
        let configuration = EmailConfiguration(
            host: "smtp.example.com", port: 587, username: "u", password: "p",
            from: "from@example.com",
            recipients: ["to@example.com\nBcc: evil@example.com"])
        XCTAssertThrowsError(try configuration.validate()) {
            XCTAssertEqual($0 as? EmailConfiguration.ValidationError, .invalidRecipient)
        }
    }

    func testCurlConfigurationEscapesAndPicksTLSMode() {
        let configuration = EmailConfiguration(
            host: "smtp.example.com", port: 587, username: "u\"ser", password: "p\\ass",
            from: "from@example.com", recipients: ["to@example.com"])
        let startTLS = CurlEmailTransport.configurationFile(configuration)
        XCTAssertTrue(startTLS.contains("url = \"smtp://smtp.example.com:587\""))
        XCTAssertTrue(startTLS.contains("ssl-reqd = true"))
        XCTAssertTrue(startTLS.contains("user = \"u\\\"ser:p\\\\ass\""))

        var implicit = configuration
        implicit.port = 465
        let tls = CurlEmailTransport.configurationFile(implicit)
        XCTAssertTrue(tls.contains("url = \"smtps://smtp.example.com:465\""))
        XCTAssertFalse(tls.contains("ssl-reqd"))
    }

    // MARK: - Service loop

    @MainActor
    func testServiceRecordsARunAndSendsOneWebhook() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("lanfi-unattended-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }

        let secrets = MemorySecrets()
        secrets.save(
            "https://example.com/hook", for: UnattendedCheckKeychain.webhookURLAccount)
        RecordingURLProtocol.reset()
        let configuration = URLSessionConfiguration.ephemeral
        configuration.protocolClasses = [RecordingURLProtocol.self]
        let session = URLSession(configuration: configuration)
        let service = UnattendedCheckService(
            store: UnattendedCheckStore(directory: directory),
            executor: FakeExecutor(),
            webhookTransport: URLSessionWebhookTransport(session: session),
            emailTransport: FakeEmailTransport(),
            notifier: NoopNotifier(),
            secrets: secrets,
            retrySleep: { _ in },
            startAutomatically: false)
        service.saveDelivery(
            AlertDeliverySettings(
                webhookEnabled: true, batchWindowSeconds: 0, cooldownMinutes: 0))

        XCTAssertTrue(service.delivery.webhookEnabled)
        XCTAssertTrue(service.hasWebhookURL)
        let profile = try XCTUnwrap(service.profiles.first)
        let run = await service.runNow(profileID: profile.id)
        XCTAssertEqual(run?.verdict, .failed)
        XCTAssertEqual(service.runs.count, 1)
        XCTAssertNil(service.lastDeliveryMessage)
        let bodies = RecordingURLProtocol.bodies()
        XCTAssertEqual(bodies.count, 1)
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let delivered = try decoder.decode(
            AlertDeliveryPayload.self, from: try XCTUnwrap(bodies.first))
        XCTAssertEqual(delivered.event, .checkFailed)
        XCTAssertEqual(delivered.failedChecks, ["DNS"])
    }

    @MainActor
    func testServiceRetriesA500AndSurfacesIt() async throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("lanfi-unattended-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let secrets = MemorySecrets()
        secrets.save("https://example.com/hook", for: UnattendedCheckKeychain.webhookURLAccount)
        let transport = CountingWebhookTransport(answers: [
            .retryable("HTTP 500"), .delivered(statusCode: 200),
        ])
        let service = UnattendedCheckService(
            store: UnattendedCheckStore(directory: directory),
            executor: FakeExecutor(),
            webhookTransport: transport,
            emailTransport: FakeEmailTransport(),
            notifier: NoopNotifier(),
            secrets: secrets,
            retrySleep: { _ in },
            startAutomatically: false)
        service.saveDelivery(
            AlertDeliverySettings(
                webhookEnabled: true, batchWindowSeconds: 0, cooldownMinutes: 0))
        let profile = try XCTUnwrap(service.profiles.first)
        _ = await service.runNow(profileID: profile.id)
        let requestCount = await transport.currentCount()
        XCTAssertEqual(requestCount, 2)
        XCTAssertNil(service.lastDeliveryMessage)
    }

    func testStoreRoundTripsProfilesAndRuns() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("lanfi-unattended-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = UnattendedCheckStore(directory: directory)
        let profile = ConnectivityCheckProfile(name: "Office", checks: [.dns])
        let run = ConnectivityCheckRun(
            profile: profile, items: [item(.dns, .passed)], startedAt: start, finishedAt: start)
        store.save(
            UnattendedCheckSnapshot(
                profiles: [profile], delivery: AlertDeliverySettings(), runs: [run]),
            now: start.addingTimeInterval(60))
        let loaded = store.load(now: start.addingTimeInterval(60))
        XCTAssertEqual(loaded.profiles, [profile])
        XCTAssertEqual(loaded.runs.count, 1)
    }
}

// MARK: - Fakes

private struct FakeExecutor: ConnectivityCheckExecuting {
    var results: [ConnectivityCheckKind: ConnectivityCheckItem] = [
        .gateway: ConnectivityCheckItem(
            kind: .gateway, outcome: .passed, detail: "ok", latencyMilliseconds: 3),
        .dns: ConnectivityCheckItem(
            kind: .dns, outcome: .failed, detail: "no answer", latencyMilliseconds: nil),
        .http: ConnectivityCheckItem(
            kind: .http, outcome: .passed, detail: "HTTP 200", latencyMilliseconds: 20),
    ]

    func execute(
        _ kind: ConnectivityCheckKind, profile: ConnectivityCheckProfile
    ) async -> ConnectivityCheckItem {
        results[kind]
            ?? ConnectivityCheckItem(
                kind: kind, outcome: .skipped, detail: "skipped", latencyMilliseconds: nil)
    }
}

private actor CountingWebhookTransport: WebhookTransport {
    private(set) var requestCount = 0
    private var answers: [WebhookDeliveryResult]

    init(answers: [WebhookDeliveryResult] = []) {
        self.answers = answers
    }

    func currentCount() -> Int { requestCount }

    func post(_ request: URLRequest) async -> WebhookDeliveryResult {
        requestCount += 1
        guard !answers.isEmpty else { return .delivered(statusCode: 200) }
        return answers.removeFirst()
    }
}

private actor FakeEmailTransport: EmailTransport {
    private(set) var sent: [EmailMessage] = []

    func send(_ message: EmailMessage, configuration: EmailConfiguration) async throws {
        sent.append(message)
    }
}

private struct NoopNotifier: UserNotifying {
    func notify(title: String, body: String) async {}
}

private final class MemorySecrets: SecretStoring, @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: String] = [:]

    func value(for account: String) -> String? {
        lock.lock()
        defer { lock.unlock() }
        return values[account]
    }

    func save(_ value: String, for account: String) {
        lock.lock()
        defer { lock.unlock() }
        values[account] = value
    }

    func delete(for account: String) {
        lock.lock()
        defer { lock.unlock() }
        values.removeValue(forKey: account)
    }
}

// MARK: - URL protocol stub

/// Records the webhook bodies URLSession sends without opening a socket. The
/// transport is the real `URLSessionWebhookTransport`; only the network below
/// it is replaced, and each request is answered 200.
private final class RecordingURLProtocol: URLProtocol {
    private static let lock = NSLock()
    private static var recorded: [Data] = []

    static func reset() {
        lock.lock()
        defer { lock.unlock() }
        recorded = []
    }

    static func bodies() -> [Data] {
        lock.lock()
        defer { lock.unlock() }
        return recorded
    }

    private static func record(_ body: Data) {
        lock.lock()
        defer { lock.unlock() }
        recorded.append(body)
    }

    override class func canInit(with request: URLRequest) -> Bool { true }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        Self.record(request.httpBody ?? Self.read(request.httpBodyStream))
        guard let url = request.url,
            let response = HTTPURLResponse(
                url: url, statusCode: 200, httpVersion: "HTTP/1.1",
                headerFields: ["Content-Length": "2"])
        else {
            client?.urlProtocol(self, didFailWithError: URLError(.badURL))
            return
        }
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data("ok".utf8))
        client?.urlProtocolDidFinishLoading(self)
    }

    override func stopLoading() {}

    /// URLSession moves a request body into a stream before the protocol sees
    /// it, so a recorded request can carry either shape.
    private static func read(_ stream: InputStream?) -> Data {
        guard let stream else { return Data() }
        stream.open()
        defer { stream.close() }
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4_096)
        while stream.hasBytesAvailable {
            let count = stream.read(&buffer, maxLength: buffer.count)
            guard count > 0 else { break }
            data.append(buffer, count: count)
        }
        return data
    }
}
