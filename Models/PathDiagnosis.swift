import Foundation

/// The measurements one "is it my Wi-Fi or my provider?" test needs.
///
/// Every field is optional: a test that could not measure a layer leaves it
/// nil instead of writing a zero, so an absent number is never read as a good
/// one.
struct PathSignals: Equatable, Codable, Sendable {
    /// Signal of the link the test ran on, in dBm.
    var rssi: Int?
    /// Signal-to-noise ratio of the same link, in dB.
    var snr: Int?
    /// Round trip to the default gateway.
    var gatewayMs: Double?
    /// Round trip to the first public host.
    var upstreamMs: Double?
    /// Packet loss to the first public host, in percent.
    var lossPercent: Double?
    /// Name lookup time.
    var dnsMs: Double?
    /// Secure handshake time.
    var tlsMs: Double?
    /// Time until the first byte of the response.
    var firstByteMs: Double?

    var hasAnyMeasurement: Bool {
        rssi != nil || snr != nil || gatewayMs != nil || upstreamMs != nil
            || lossPercent != nil || dnsMs != nil || tlsMs != nil || firstByteMs != nil
    }
}

/// The layer a test walks through, in the order a packet does.
enum PathLayer: String, CaseIterable, Codable, Sendable {
    case link
    case gateway
    case upstream
    case dns
    case secure
    case server

    var title: String {
        switch self {
        case .link: return String(localized: "Wi-Fi link")
        case .gateway: return String(localized: "Router")
        case .upstream: return String(localized: "Provider")
        case .dns: return String(localized: "Name lookup")
        case .secure: return String(localized: "Secure handshake")
        case .server: return String(localized: "Server")
        }
    }
}

/// Who the evidence points at. `none` means every measured layer passed;
/// `unknown` means too little was measured to say anything.
enum PathOwner: String, Codable, Sendable {
    case wifi
    case localNetwork
    case isp
    case dns
    case path
    case server
    case healthy
    case unknown

    var title: String {
        switch self {
        case .wifi: return String(localized: "The Wi-Fi link")
        case .localNetwork: return String(localized: "Your router or access point")
        case .isp: return String(localized: "Your provider")
        case .dns: return String(localized: "The DNS resolver")
        case .path: return String(localized: "The path to the server")
        case .server: return String(localized: "The server")
        case .healthy: return String(localized: "Every measured layer passed")
        case .unknown: return String(localized: "Not enough data")
        }
    }
}

/// The ordered result: every layer with its verdict, and the first one that
/// failed carrying the blame.
struct PathDiagnosis: Equatable, Codable, Sendable {
    struct Check: Identifiable, Equatable, Codable, Sendable {
        let layer: PathLayer
        /// nil when the layer was not measured.
        let passed: Bool?
        let detail: String

        var id: String { layer.rawValue }
    }

    let owner: PathOwner
    let checks: [Check]
    /// The numbers the verdict was built from. Nil for a report stored before
    /// the signals were kept, so an old run stays readable instead of missing.
    var signals: PathSignals? = nil

    /// The first layer that failed, which is the one worth fixing.
    var firstFailure: PathLayer? {
        checks.first { $0.passed == false }?.layer
    }
}

/// One past run of the path check, as one row of the timeline.
struct PathPoint: Identifiable, Equatable, Sendable {
    let id: String
    let at: Date
    let owner: PathOwner
    let failedChecks: Int
    let warningChecks: Int
    let rssi: Int?
    let gatewayMs: Double?
    let upstreamMs: Double?
    let dnsMs: Double?
    let tlsMs: Double?
    let firstByteMs: Double?
}

/// Builds the run timeline from stored reports. A number a run did not measure
/// stays nil, so the row prints a dash instead of a zero.
/// One entry of the combined timeline: a path check run or a Wi-Fi monitor
/// event, in time order. The report uses it to show whether a failed check
/// came right after a roam or a disconnect.
struct PathTimelineEntry: Identifiable, Equatable, Sendable {
    enum Source: Equatable, Sendable {
        case run(PathPoint)
        case event(kind: String, detail: String)
    }

    let id: String
    let at: Date
    let source: Source
}

enum PathTimeline {
    /// Runs and monitor events in one list, oldest first.
    static func merged(
        history: [DiagnosticsReport], events: [MonitorEvent]
    ) -> [PathTimelineEntry] {
        let runs = points(from: history).map { point in
            PathTimelineEntry(id: "run-\(point.id)", at: point.at, source: .run(point))
        }
        let monitor = events.map { event in
            PathTimelineEntry(
                id: "event-\(event.id.uuidString)", at: event.at,
                source: .event(kind: event.kind.title, detail: event.detail))
        }
        return (runs + monitor).sorted { $0.at < $1.at }
    }

    static func points(from reports: [DiagnosticsReport]) -> [PathPoint] {
        reports.sorted { $0.startedAt < $1.startedAt }.map { report in
            let signals = report.pathDiagnosis?.signals
            return PathPoint(
                id: report.id,
                at: report.startedAt,
                owner: report.pathDiagnosis?.owner ?? .unknown,
                failedChecks: report.failedCount,
                warningChecks: report.warningCount,
                rssi: signals?.rssi ?? report.snapshot.rssi,
                gatewayMs: signals?.gatewayMs,
                upstreamMs: signals?.upstreamMs,
                dnsMs: signals?.dnsMs,
                tlsMs: signals?.tlsMs,
                firstByteMs: signals?.firstByteMs
            )
        }
    }
}

/// Turns measurements into a verdict by walking the path in order.
///
/// The rule is the one ISPs, Apple and every traceroute guide repeat: blame the
/// first layer that fails, not the layer with the worst number. A slow server
/// does not make the Wi-Fi bad, and a good speed test does not make a weak link
/// fine.
enum PathDiagnoser {
    /// Below this SNR a voice call is not stable. Apple's enterprise design
    /// target is 25 dB; 20 dB is the looser data floor.
    static let snrMinimum = 20
    /// Signal where a network starts to feel unreliable.
    static let weakSignalDbm = -70
    /// Signal where macOS starts looking for another access point.
    static let roamSignalDbm = -75
    /// A gateway on the same LAN should answer well under this.
    static let slowGatewayMs = 20.0
    /// A public host inside the country is usually faster than this.
    static let slowUpstreamMs = 150.0
    /// Real-time media tolerates about this much loss.
    static let mediaLossPercent = 2.0
    /// Above this a name lookup feels slow.
    static let slowDNSMs = 100.0
    /// Above this a secure handshake suggests distance or a cold session.
    static let slowHandshakeMs = 300.0
    /// Above this the server, not the network, is the likely cause.
    static let slowFirstByteMs = 800.0

    static func diagnose(_ signals: PathSignals) -> PathDiagnosis {
        var checks: [PathDiagnosis.Check] = []

        checks.append(linkCheck(signals))
        checks.append(gatewayCheck(signals))
        checks.append(upstreamCheck(signals))
        checks.append(dnsCheck(signals))
        checks.append(secureCheck(signals))
        checks.append(serverCheck(signals))

        let owner: PathOwner
        if let failure = checks.first(where: { $0.passed == false }) {
            switch failure.layer {
            case .link: owner = .wifi
            case .gateway: owner = .localNetwork
            case .upstream: owner = .isp
            case .dns: owner = .dns
            case .secure: owner = .path
            case .server: owner = .server
            }
        } else if checks.contains(where: { $0.passed == true }) {
            owner = .healthy
        } else {
            owner = .unknown
        }
        return PathDiagnosis(owner: owner, checks: checks)
    }

    private static func linkCheck(_ signals: PathSignals) -> PathDiagnosis.Check {
        if let snr = signals.snr, snr < snrMinimum {
            return PathDiagnosis.Check(
                layer: .link, passed: false,
                detail: String(
                    format: String(
                        localized:
                            "Signal-to-noise ratio is %lld dB, below the %lld dB a stable call needs."
                    ), snr, snrMinimum))
        }
        if let rssi = signals.rssi, rssi < roamSignalDbm {
            return PathDiagnosis.Check(
                layer: .link, passed: false,
                detail: String(
                    format: String(
                        localized:
                            "Signal is %lld dBm, below the %lld dBm where macOS starts looking for another access point."
                    ), rssi, roamSignalDbm))
        }
        if let rssi = signals.rssi, rssi < weakSignalDbm {
            return PathDiagnosis.Check(
                layer: .link, passed: true,
                detail: String(
                    format: String(
                        localized:
                            "Signal is %lld dBm. Weak, but above the roaming threshold, so the link is not the first suspect."
                    ), rssi))
        }
        if let rssi = signals.rssi {
            return PathDiagnosis.Check(
                layer: .link, passed: true,
                detail: String(
                    format: String(localized: "Signal is %lld dBm, a healthy level."), rssi))
        }
        return PathDiagnosis.Check(
            layer: .link, passed: nil,
            detail: String(localized: "The link was not measured."))
    }

    private static func gatewayCheck(_ signals: PathSignals) -> PathDiagnosis.Check {
        guard let gateway = signals.gatewayMs else {
            return PathDiagnosis.Check(
                layer: .gateway, passed: nil,
                detail: String(localized: "The router was not measured."))
        }
        if gateway > slowGatewayMs {
            return PathDiagnosis.Check(
                layer: .gateway, passed: false,
                detail: String(
                    format: String(
                        localized:
                            "The router answers in %.0f ms, above the %.0f ms a local hop should take. The air or the router is busy."
                    ), gateway, slowGatewayMs))
        }
        return PathDiagnosis.Check(
            layer: .gateway, passed: true,
            detail: String(
                format: String(localized: "The router answers in %.0f ms, a healthy local hop."),
                gateway))
    }

    private static func upstreamCheck(_ signals: PathSignals) -> PathDiagnosis.Check {
        var reasons: [String] = []
        if let loss = signals.lossPercent, loss > mediaLossPercent {
            reasons.append(
                String(
                    format: String(localized: "%1$.1f%% packet loss, above %2$.1f%%."),
                    loss, mediaLossPercent))
        }
        if let upstream = signals.upstreamMs, upstream > slowUpstreamMs {
            reasons.append(
                String(
                    format: String(localized: "A public host answers in %.0f ms."), upstream))
        }
        guard !reasons.isEmpty else {
            guard signals.upstreamMs != nil || signals.lossPercent != nil else {
                return PathDiagnosis.Check(
                    layer: .upstream, passed: nil,
                    detail: String(localized: "The provider was not measured."))
            }
            return PathDiagnosis.Check(
                layer: .upstream, passed: true,
                detail: String(localized: "The first public host answers on time with no loss."))
        }
        return PathDiagnosis.Check(
            layer: .upstream, passed: false, detail: reasons.joined(separator: " "))
    }

    private static func dnsCheck(_ signals: PathSignals) -> PathDiagnosis.Check {
        guard let dns = signals.dnsMs else {
            return PathDiagnosis.Check(
                layer: .dns, passed: nil,
                detail: String(localized: "The name lookup was not measured."))
        }
        if dns > slowDNSMs {
            return PathDiagnosis.Check(
                layer: .dns, passed: false,
                detail: String(
                    format: String(
                        localized:
                            "The name lookup takes %.0f ms, above the %.0f ms that feels instant."
                    ), dns, slowDNSMs))
        }
        return PathDiagnosis.Check(
            layer: .dns, passed: true,
            detail: String(
                format: String(localized: "The name lookup takes %.0f ms."), dns))
    }

    private static func secureCheck(_ signals: PathSignals) -> PathDiagnosis.Check {
        guard let tls = signals.tlsMs else {
            return PathDiagnosis.Check(
                layer: .secure, passed: nil,
                detail: String(localized: "The secure handshake was not measured."))
        }
        if tls > slowHandshakeMs {
            return PathDiagnosis.Check(
                layer: .secure, passed: false,
                detail: String(
                    format: String(
                        localized:
                            "The secure handshake takes %.0f ms, above the %.0f ms a short path needs."
                    ), tls, slowHandshakeMs))
        }
        return PathDiagnosis.Check(
            layer: .secure, passed: true,
            detail: String(
                format: String(localized: "The secure handshake takes %.0f ms."), tls))
    }

    private static func serverCheck(_ signals: PathSignals) -> PathDiagnosis.Check {
        guard let firstByte = signals.firstByteMs else {
            return PathDiagnosis.Check(
                layer: .server, passed: nil,
                detail: String(localized: "The first byte was not measured."))
        }
        if firstByte > slowFirstByteMs {
            return PathDiagnosis.Check(
                layer: .server, passed: false,
                detail: String(
                    format: String(
                        localized:
                            "The server sends its first byte after %.0f ms, above the %.0f ms that feels instant."
                    ), firstByte, slowFirstByteMs))
        }
        return PathDiagnosis.Check(
            layer: .server, passed: true,
            detail: String(
                format: String(localized: "The server sends its first byte after %.0f ms."),
                firstByte))
    }
}
