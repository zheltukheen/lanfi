import Foundation
import Security

/// The immutable system root list. User and admin trust settings are kept out
/// of it on purpose, so re-evaluating a chain against only these roots shows
/// whether a non-public CA is in the path.
enum TLSInterceptionTrust {
    static let systemRoots: [SecCertificate] = {
        var raw: CFArray?
        let status = SecTrustSettingsCopyCertificates(.system, &raw)
        guard status == errSecSuccess, let array = raw as? [SecCertificate] else { return [] }
        return array
    }()

    static var hasSystemRoots: Bool { !systemRoots.isEmpty }

    static func isValidWithSystemRootsOnly(chain: [SecCertificate], policy: SecPolicy) -> Bool {
        guard !systemRoots.isEmpty else { return false }
        var trust: SecTrust?
        guard
            SecTrustCreateWithCertificates(chain as CFArray, policy, &trust) == errSecSuccess,
            let trust
        else { return false }
        SecTrustSetAnchorCertificates(trust, systemRoots as CFArray)
        SecTrustSetAnchorCertificatesOnly(trust, true)
        var error: CFError?
        return SecTrustEvaluateWithError(trust, &error)
    }
}

protocol TLSInterceptionProbing: Sendable {
    func probe(host: String, port: UInt16, timeout: TimeInterval) async
        -> TLSInterceptionProbe
}

/// One HTTPS handshake per host. Only the handshake and the certificate chain
/// are read; the response body is never used or stored.
struct URLSessionTLSInterceptionProber: TLSInterceptionProbing {
    func probe(host: String, port: UInt16, timeout: TimeInterval = 8) async -> TLSInterceptionProbe {
        guard TLSInterceptionTrust.hasSystemRoots else {
            return TLSInterceptionProbe(
                host: host, rootSubject: nil, trustedBySystem: false,
                validWithSystemRootsOnly: false,
                error: String(localized: "The system root list could not be read."))
        }
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.port = Int(port)
        guard let url = components.url else {
            return TLSInterceptionProbe(
                host: host, rootSubject: nil, trustedBySystem: false,
                validWithSystemRootsOnly: false,
                error: String(localized: "The probe host could not be built."))
        }

        return await withCheckedContinuation { continuation in
            let delegate = TLSInterceptionSessionDelegate(
                host: host, continuation: continuation)
            let configuration = URLSessionConfiguration.ephemeral
            configuration.timeoutIntervalForRequest = timeout
            configuration.timeoutIntervalForResource = timeout
            let session = URLSession(
                configuration: configuration, delegate: delegate, delegateQueue: nil)
            delegate.session = session
            let task = session.dataTask(with: url) { [weak delegate] _, _, error in
                if let error {
                    delegate?.finish(
                        TLSInterceptionProbe(
                            host: host, rootSubject: nil, trustedBySystem: false,
                            validWithSystemRootsOnly: false,
                            error: error.localizedDescription))
                }
            }
            delegate.task = task
            task.resume()

            DispatchQueue.global().asyncAfter(deadline: .now() + timeout + 1) { [weak delegate] in
                delegate?.finish(
                    TLSInterceptionProbe(
                        host: host, rootSubject: nil, trustedBySystem: false,
                        validWithSystemRootsOnly: false,
                        error: String(localized: "The TLS handshake did not finish in time.")))
            }
        }
    }
}

private final class TLSInterceptionSessionDelegate: NSObject, URLSessionDelegate, @unchecked Sendable {
    private let host: String
    private let continuation: CheckedContinuation<TLSInterceptionProbe, Never>
    private let lock = NSLock()
    private var finished = false
    weak var session: URLSession?
    var task: URLSessionDataTask?

    init(host: String, continuation: CheckedContinuation<TLSInterceptionProbe, Never>) {
        self.host = host
        self.continuation = continuation
    }

    func finish(_ result: TLSInterceptionProbe) {
        lock.lock()
        if finished {
            lock.unlock()
            return
        }
        finished = true
        lock.unlock()
        task?.cancel()
        session?.invalidateAndCancel()
        continuation.resume(returning: result)
    }

    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        guard
            challenge.protectionSpace.authenticationMethod
                == NSURLAuthenticationMethodServerTrust,
            let trust = challenge.protectionSpace.serverTrust
        else {
            completionHandler(.performDefaultHandling, nil)
            return
        }

        let chain = (SecTrustCopyCertificateChain(trust) as? [SecCertificate]) ?? []
        guard !chain.isEmpty else {
            completionHandler(.cancelAuthenticationChallenge, nil)
            finish(
                TLSInterceptionProbe(
                    host: host, rootSubject: nil, trustedBySystem: false,
                    validWithSystemRootsOnly: false,
                    error: String(localized: "The server did not present a certificate chain.")))
            return
        }

        let policy = SecPolicyCreateSSL(true, host as CFString)
        SecTrustSetPolicies(trust, policy)
        var error: CFError?
        let trustedBySystem = SecTrustEvaluateWithError(trust, &error)
        let validWithSystemRootsOnly = TLSInterceptionTrust.isValidWithSystemRootsOnly(
            chain: chain, policy: policy)
        let rootSubject = chain.last.flatMap {
            SecCertificateCopySubjectSummary($0) as String?
        }
        completionHandler(.cancelAuthenticationChallenge, nil)
        finish(
            TLSInterceptionProbe(
                host: host,
                rootSubject: rootSubject,
                trustedBySystem: trustedBySystem,
                validWithSystemRootsOnly: validWithSystemRootsOnly,
                error: nil))
    }
}

/// Runs the probe set and adds the proxy context that can explain the path.
struct TLSInterceptionAuditor: Sendable {
    var prober: any TLSInterceptionProbing = URLSessionTLSInterceptionProber()
    var proxyProvider: @Sendable () -> CaptivePortalProxy = { SystemProxyReader.current() }

    func run(hosts: [String] = TLSInterceptionAnalyzer.defaultHosts) async
        -> TLSInterceptionReport
    {
        let port = TLSInterceptionAnalyzer.defaultPort
        let prober = prober
        let results = await withTaskGroup(of: TLSInterceptionProbe.self) { group in
            for host in hosts {
                group.addTask { await prober.probe(host: host, port: port, timeout: 8) }
            }
            var collected: [TLSInterceptionProbe] = []
            for await result in group { collected.append(result) }
            return collected
        }
        let ordered = hosts.compactMap { host in results.first { $0.host == host } }
        return TLSInterceptionAnalyzer.analyze(
            probes: ordered, proxy: proxyProvider())
    }
}
