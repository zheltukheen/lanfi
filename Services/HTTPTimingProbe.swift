import Foundation

/// The four HTTP timings one request can report, in seconds.
///
/// A phase that did not happen stays nil: a reused connection has no DNS or
/// handshake to measure, and Apple reports that as a missing date, not as zero.
struct HTTPTimings: Equatable, Sendable {
    var dns: TimeInterval?
    var tcpConnect: TimeInterval?
    var tlsHandshake: TimeInterval?
    var timeToFirstByte: TimeInterval?
    /// The negotiated protocol, for the evidence line.
    var networkProtocol: String?
}

/// Measures name lookup, TCP connect, TLS handshake and time to first byte for
/// one HTTPS request.
///
/// A fresh ephemeral session per sample keeps the connection pool cold, so the
/// phases are real and not a reused socket. A random query value stops any
/// cache from answering instead of the network.
enum HTTPTimingProbe {
    enum ProbeError: Error, Equatable {
        case badURL
        case metricsUnavailable
        case noNetworkTransaction
        case reusedConnection
    }

    /// `url` should answer a small body without redirects.
    static func measure(_ url: URL, timeout: TimeInterval = 15) async throws -> HTTPTimings {
        guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            throw ProbeError.badURL
        }
        let existingItems = components.queryItems ?? []
        components.queryItems =
            existingItems + [URLQueryItem(name: "cb", value: UUID().uuidString)]
        guard let requestURL = components.url else { throw ProbeError.badURL }

        var request = URLRequest(
            url: requestURL, cachePolicy: .reloadIgnoringLocalCacheData,
            timeoutInterval: timeout)
        request.httpMethod = "GET"
        request.setValue("no-store", forHTTPHeaderField: "Cache-Control")

        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = URLCache(memoryCapacity: 0, diskCapacity: 0, diskPath: nil)
        configuration.httpShouldSetCookies = false
        configuration.httpCookieStorage = nil
        // A wait for connectivity hides the connect phase inside a blocked state.
        configuration.waitsForConnectivity = false
        configuration.timeoutIntervalForRequest = timeout
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }

        let collector = MetricsCollector()
        _ = try await session.data(for: request, delegate: collector)

        var metrics = collector.metrics
        if metrics == nil {
            // The delegate callback can land just after the call returns.
            try? await Task.sleep(nanoseconds: 50_000_000)
            metrics = collector.metrics
        }
        guard let metrics else { throw ProbeError.metricsUnavailable }
        return try timings(from: metrics)
    }

    static func timings(from metrics: URLSessionTaskMetrics) throws -> HTTPTimings {
        let transactions = metrics.transactionMetrics
        guard let last = transactions.last(where: { $0.resourceFetchType == .networkLoad })
        else { throw ProbeError.noNetworkTransaction }
        // The transaction that opened the socket carries the setup phases.
        let opening =
            transactions.first(where: { $0.resourceFetchType == .networkLoad && !$0.isReusedConnection })
            ?? last
        guard !opening.isReusedConnection else { throw ProbeError.reusedConnection }

        func span(_ start: Date?, _ end: Date?) -> TimeInterval? {
            guard let start, let end else { return nil }
            return max(0, end.timeIntervalSince(start))
        }

        return HTTPTimings(
            dns: span(opening.domainLookupStartDate, opening.domainLookupEndDate),
            // `connectEndDate` already includes the handshake, so TCP stops there.
            tcpConnect: span(
                opening.connectStartDate,
                opening.secureConnectionStartDate ?? opening.connectEndDate),
            tlsHandshake: span(
                opening.secureConnectionStartDate, opening.secureConnectionEndDate),
            timeToFirstByte: span(last.requestStartDate, last.responseStartDate),
            networkProtocol: last.networkProtocolName
        )
    }

    private final class MetricsCollector: NSObject, URLSessionTaskDelegate, @unchecked Sendable {
        private let lock = NSLock()
        private var value: URLSessionTaskMetrics?

        var metrics: URLSessionTaskMetrics? {
            lock.lock()
            defer { lock.unlock() }
            return value
        }

        func urlSession(
            _ session: URLSession, task: URLSessionTask,
            didFinishCollecting metrics: URLSessionTaskMetrics
        ) {
            lock.lock()
            value = metrics
            lock.unlock()
        }
    }
}
