import SwiftUI

/// G35 settings: the scheduled check profiles, the delivery channels and the
/// recent recorded runs. Embedded as sections of the Automation settings form,
/// so the service is owned by the app, not by this view.
struct UnattendedCheckSettingsView: View {
    @ObservedObject var service: UnattendedCheckService

    @State private var selectedProfileID: UUID?
    @State private var draft = ConnectivityCheckProfile.default
    @State private var delivery = AlertDeliverySettings()
    @State private var webhookURL = ""
    @State private var smtpPassword = ""
    @State private var testResult: String?
    @State private var testSucceeded = false
    @State private var profileMessage: String?
    @State private var deliveryMessage: String?

    var body: some View {
        Group {
            Section("Scheduled connectivity checks") {
                profilePicker
                if service.profiles.isEmpty {
                    Text("No check profile yet. Add one to run a scheduled pass/fail check.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    profileEditor
                }
            }

            Section("Delivery") {
                deliveryEditor
            }

            Section("Recent runs") {
                recentRuns
            }
        }
        .onAppear(perform: loadDrafts)
    }

    private func loadDrafts() {
        delivery = service.delivery
        if selectedProfileID == nil, let first = service.profiles.first {
            selectedProfileID = first.id
            draft = first
        }
    }

    private var intervalOptions: [Int] {
        let standard = [5, 15, 30, 60, 120, 360, 1_440]
        return standard.contains(draft.intervalMinutes)
            ? standard : (standard + [draft.intervalMinutes]).sorted()
    }

    private var runButtonTitle: LocalizedStringKey {
        service.isRunning ? "Running…" : "Run now"
    }

    private var webhookPlaceholder: LocalizedStringKey {
        service.hasWebhookURL
            ? "Webhook URL (stored in Keychain; type to replace)" : "Webhook URL"
    }

    private var passwordPlaceholder: LocalizedStringKey {
        service.hasSMTPPassword
            ? "Password (stored in Keychain; type to replace)" : "Password"
    }

    // MARK: - Profile

    private var profilePicker: some View {
        HStack {
            Picker("Profile", selection: $selectedProfileID) {
                ForEach(service.profiles) { profile in
                    Text(profile.name).tag(Optional(profile.id))
                }
            }
            .onChange(of: selectedProfileID) { id in
                guard let profile = service.profiles.first(where: { $0.id == id }) else { return }
                draft = profile
            }
            Button("Add") {
                let profile = service.addProfile()
                selectedProfileID = profile.id
                draft = profile
            }
            Button("Remove", role: .destructive) {
                guard let id = selectedProfileID else { return }
                service.removeProfile(id: id)
                selectedProfileID = service.profiles.first?.id
                draft = service.profiles.first ?? .default
            }
            .disabled(selectedProfileID == nil)
        }
    }

    private var profileEditor: some View {
        Group {
            TextField("Name", text: $draft.name)
            Toggle("Enabled", isOn: $draft.enabled)
            Picker("Every", selection: $draft.intervalMinutes) {
                ForEach(intervalOptions, id: \.self) { minutes in
                    Text(minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h").tag(minutes)
                }
            }
            HStack(spacing: DesignToken.Spacing.large) {
                ForEach(ConnectivityCheckKind.allCases) { kind in
                    Toggle(
                        kind.title,
                        isOn: Binding(
                            get: { draft.checks.contains(kind) },
                            set: { included in
                                if included {
                                    if !draft.checks.contains(kind) { draft.checks.append(kind) }
                                } else {
                                    draft.checks.removeAll { $0 == kind }
                                }
                            }))
                }
            }
            if draft.checks.contains(.http) {
                TextField("HTTP target", text: $draft.httpTarget)
            }
            Toggle(
                "Fail above a latency limit",
                isOn: Binding(
                    get: { draft.maxLatencyMilliseconds != nil },
                    set: { enabled in
                        draft.maxLatencyMilliseconds = enabled ? 2_000 : nil
                    }))
            if let limit = draft.maxLatencyMilliseconds {
                Stepper(
                    "Latency limit: \(limit) ms",
                    value: Binding(
                        get: { draft.maxLatencyMilliseconds ?? 2_000 },
                        set: { draft.maxLatencyMilliseconds = $0 }),
                    in: 100...30_000, step: 100)
            }
            HStack {
                Button("Save profile") {
                    service.update(draft)
                    profileMessage = String(localized: "Profile saved.")
                }
                Button(runButtonTitle) {
                    Task { _ = await service.runNow(profileID: draft.id) }
                }
                .disabled(service.isRunning)
                StatusPill(
                    text: draft.enabled ? String(localized: "On") : String(localized: "Off"),
                    tone: draft.enabled ? .good : .neutral)
                if let last = service.lastRun(for: draft.id) {
                    StatusPill(text: last.verdict.title, tone: tone(for: last.verdict))
                }
                if let profileMessage {
                    Text(profileMessage)
                        .font(.caption)
                        .foregroundColor(AppPalette.ok)
                }
            }
            if let next = draft.nextRun(after: service.lastRun(for: draft.id)?.startedAt) {
                Text(
                    String(
                        format: String(localized: "Next check: %@"),
                        next.formatted(date: .abbreviated, time: .shortened))
                )
                .font(.caption2)
                .foregroundColor(.secondary)
            }
            if let trend = service.trend(for: draft.id) {
                Text(
                    "\(trend.points.count) run(s) · \(trend.passRate.map { "\(Int(($0 * 100).rounded()))%" } ?? "—") passed"
                )
                .font(.caption)
                .foregroundColor(.secondary)
            }
        }
    }

    // MARK: - Delivery

    private var deliveryEditor: some View {
        Group {
            if !delivery.webhookEnabled && !delivery.emailEnabled {
                Text("Enable a webhook or email first.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            Toggle("Send to a webhook", isOn: $delivery.webhookEnabled)
            if delivery.webhookEnabled {
                Picker("Webhook shape", selection: $delivery.webhookFormat) {
                    ForEach(WebhookFormat.allCases) { format in
                        Text(format.title).tag(format)
                    }
                }
                SecureField(webhookPlaceholder, text: $webhookURL)
            }
            Toggle("Send email", isOn: $delivery.emailEnabled)
            if delivery.emailEnabled {
                TextField("SMTP host", text: $delivery.emailHost)
                TextField(
                    "Port", value: $delivery.emailPort, format: .number)
                TextField("Username", text: $delivery.emailUsername)
                SecureField(passwordPlaceholder, text: $smtpPassword)
                TextField("From", text: $delivery.emailFrom)
                TextField("To (comma separated)", text: $delivery.emailTo)
            }
            Toggle("On failure", isOn: $delivery.notifyOnFailure)
            Toggle("On recovery", isOn: $delivery.notifyOnRecovery)
            Stepper(
                "Batch window: \(delivery.batchWindowSeconds) s",
                value: $delivery.batchWindowSeconds, in: 0...600, step: 30)
            Stepper(
                "Cooldown: \(delivery.cooldownMinutes) min",
                value: $delivery.cooldownMinutes, in: 0...120, step: 5)
            HStack {
                Button("Save delivery") {
                    service.saveDelivery(
                        delivery,
                        webhookURL: webhookURL.isEmpty ? nil : webhookURL,
                        smtpPassword: smtpPassword.isEmpty ? nil : smtpPassword)
                    webhookURL = ""
                    smtpPassword = ""
                    deliveryMessage = String(localized: "Delivery saved.")
                }
                Button("Send test") {
                    Task {
                        let succeeded = await service.sendTest(profile: draft)
                        testSucceeded = succeeded
                        testResult =
                            succeeded
                            ? String(localized: "Test sent.")
                            : (service.lastDeliveryMessage ?? String(localized: "Test failed."))
                    }
                }
                if let deliveryMessage {
                    Text(deliveryMessage)
                        .font(.caption)
                        .foregroundColor(AppPalette.ok)
                }
            }
            if let message = testResult ?? service.lastDeliveryMessage {
                Text(message)
                    .font(.caption)
                    .foregroundColor(testSucceeded ? AppPalette.ok : AppPalette.warning)
            }
        }
    }

    // MARK: - Runs

    private var recentRuns: some View {
        Group {
            let runs = service.recentRuns(limit: 5)
            if runs.isEmpty {
                Text("No run recorded yet.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } else {
                ForEach(runs) { run in
                    HStack(alignment: .firstTextBaseline) {
                        StatusPill(text: run.verdict.title, tone: tone(for: run.verdict))
                        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                            Text(run.profileName)
                            Text(run.summary)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        Spacer()
                        Text(run.startedAt, style: .time)
                            .font(.caption.monospacedDigit())
                            .foregroundColor(.secondary)
                    }
                }
                Button("Clear run history", role: .destructive) { service.clearRuns() }
            }
        }
    }

    private func tone(for verdict: ConnectivityRunVerdict) -> StatusTone {
        switch verdict {
        case .passed: return .good
        case .failed: return .bad
        case .skipped: return .neutral
        }
    }
}
