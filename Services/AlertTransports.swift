import Foundation

/// G35 transports: a webhook over URLSession and an SMTP hand-off through the
/// system `curl`. Both are injected, so the service's tests never touch the
/// network or a mail server.

enum WebhookDeliveryResult: Equatable, Sendable {
    case delivered(statusCode: Int)
    /// Worth another attempt: a 5xx, a 429, a timeout or no connection.
    case retryable(String)
    /// The server rejected the payload; retrying would send it again.
    case permanent(String)

    var isDelivered: Bool {
        if case .delivered = self { return true }
        return false
    }

    var message: String? {
        switch self {
        case .delivered: return nil
        case .retryable(let message), .permanent(let message): return message
        }
    }
}

protocol WebhookTransport: Sendable {
    func post(_ request: URLRequest) async -> WebhookDeliveryResult
}

struct URLSessionWebhookTransport: WebhookTransport {
    /// Injected so a test can register a `URLProtocol` stub instead of
    /// opening a socket.
    var session: URLSession = .shared

    func post(_ request: URLRequest) async -> WebhookDeliveryResult {
        do {
            let (_, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                return .retryable(String(localized: "No HTTP response."))
            }
            if (200..<300).contains(http.statusCode) {
                return .delivered(statusCode: http.statusCode)
            }
            let message = String(
                format: String(localized: "The webhook answered HTTP %lld."), http.statusCode)
            if http.statusCode >= 500 || http.statusCode == 429 {
                return .retryable(message)
            }
            return .permanent(message)
        } catch {
            return .retryable(error.localizedDescription)
        }
    }
}

/// Sends through `/usr/bin/curl`, which is the SMTP client macOS already
/// ships and the only one that speaks STARTTLS without a third-party package.
/// The password travels in a 0600 config file, never in the argument list, so
/// it does not show up in `ps`. The message itself is a 0600 temporary file
/// that is removed after the run.
struct CurlEmailTransport: EmailTransport {
    var executable = "/usr/bin/curl"

    func send(_ message: EmailMessage, configuration: EmailConfiguration) async throws {
        try configuration.validate()
        let data = message.mimeData(
            from: configuration.from, recipients: configuration.recipients)
        let directory = FileManager.default.temporaryDirectory
        let identifier = UUID().uuidString
        let messageURL = directory.appendingPathComponent("lanfi-mail-\(identifier).eml")
        let configurationURL = directory.appendingPathComponent("lanfi-mail-\(identifier).conf")
        defer {
            try? FileManager.default.removeItem(at: messageURL)
            try? FileManager.default.removeItem(at: configurationURL)
        }
        try write(data, to: messageURL)
        try write(
            Data(Self.configurationFile(configuration).utf8), to: configurationURL)

        let arguments = Self.arguments(
            configurationURL: configurationURL, messageURL: messageURL,
            configuration: configuration)
        let result = try await Task.detached(priority: .utility) {
            try ChildProcessIO.runCapturingError(executable, arguments)
        }.value
        guard result.status == 0 else {
            let detail =
                result.errorText.isEmpty
                ? String(
                    format: String(localized: "The mail server exited with status %lld."),
                    Int(result.status))
                : result.errorText
            throw EmailTransportError.rejected(detail)
        }
    }

    private func write(_ data: Data, to url: URL) throws {
        try data.write(to: url, options: [.atomic])
        try FileManager.default.setAttributes(
            [.posixPermissions: 0o600], ofItemAtPath: url.path)
    }

    static func arguments(
        configurationURL: URL, messageURL: URL, configuration: EmailConfiguration
    ) -> [String] {
        var arguments = [
            "--silent", "--show-error", "--fail-with-body",
            "--config", configurationURL.path,
            "--mail-from", configuration.from,
        ]
        for recipient in configuration.recipients {
            arguments += ["--mail-rcpt", recipient]
        }
        arguments += ["--upload-file", messageURL.path]
        return arguments
    }

    /// The values curl reads from a file: the endpoint, whether TLS is
    /// required, and the credentials. Quotes and backslashes are escaped
    /// because curl's config parser honours them inside a quoted value.
    static func configurationFile(_ configuration: EmailConfiguration) -> String {
        let implicitTLS = configuration.port == 465
        let scheme = implicitTLS ? "smtps" : "smtp"
        var lines = [
            "url = \(quoted("\(scheme)://\(configuration.host):\(configuration.port)"))"
        ]
        if !implicitTLS {
            lines.append("ssl-reqd = true")
        }
        if !configuration.username.isEmpty {
            lines.append(
                "user = \(quoted("\(configuration.username):\(configuration.password)"))")
        }
        return lines.joined(separator: "\n") + "\n"
    }

    static func quoted(_ value: String) -> String {
        let escaped =
            value
            .replacingOccurrences(of: "\r", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }
}
