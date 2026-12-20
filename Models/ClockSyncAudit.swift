import Foundation

/// One offset line printed by `sntp`.
struct ClockSyncSample: Equatable, Sendable {
    let offsetSeconds: Double
    let errorSeconds: Double
    let host: String
    let address: String
}

enum ClockSyncFailure: String, Equatable, Sendable {
    case timeout
    case dnsLookup
    case kissOfDeath
    case clockSelectFailed
    case unknown

    var text: String {
        switch self {
        case .timeout: return String(localized: "no reply before the deadline")
        case .dnsLookup: return String(localized: "DNS lookup failed")
        case .kissOfDeath: return String(localized: "the server rate-limited the request")
        case .clockSelectFailed: return String(localized: "no clock source was selected")
        case .unknown: return String(localized: "no usable reply")
        }
    }

    static func classify(_ text: String) -> ClockSyncFailure {
        let lower = text.lowercased()
        if lower.contains("kiss of death") { return .kissOfDeath }
        if lower.contains("dns lookup") || lower.contains("cannot resolve")
            || lower.contains("unknown host")
        {
            return .dnsLookup
        }
        if lower.contains("clock select") { return .clockSelectFailed }
        if lower.contains("timeout") || lower.contains("timed out") { return .timeout }
        return .unknown
    }
}

enum ClockSyncVerdict: String, Equatable, Sendable {
    case aligned
    case off
    case farOff
    case notMeasured

    var label: String {
        switch self {
        case .aligned: return String(localized: "Aligned")
        case .off: return String(localized: "Clock is off")
        case .farOff: return String(localized: "Clock is far off")
        case .notMeasured: return String(localized: "Not measured")
        }
    }
}

enum SNTPParser {
    private static let pattern =
        #"([+-]\d+\.\d+)\s+\+/-\s+(\d+\.\d+)\s+(\S+)\s+(\S+)"#

    /// Parses both the current four-field line and the legacy line that starts
    /// with a timestamp. A banner line and struct dumps are ignored.
    static func parse(_ output: String) -> [ClockSyncSample] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        var result: [ClockSyncSample] = []
        for raw in output.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("sntp ") { continue }
            let range = NSRange(line.startIndex..., in: line)
            guard let match = regex.firstMatch(in: line, range: range),
                match.numberOfRanges == 5,
                let offsetRange = Range(match.range(at: 1), in: line),
                let errorRange = Range(match.range(at: 2), in: line),
                let hostRange = Range(match.range(at: 3), in: line),
                let addressRange = Range(match.range(at: 4), in: line),
                let offset = Double(line[offsetRange]),
                let error = Double(line[errorRange])
            else { continue }
            result.append(
                ClockSyncSample(
                    offsetSeconds: offset, errorSeconds: error,
                    host: String(line[hostRange]), address: String(line[addressRange])))
        }
        return result
    }

    /// `sntp` can print one line per responding address; the smallest absolute
    /// offset is the most consistent answer.
    static func best(in output: String) -> ClockSyncSample? {
        parse(output).min { abs($0.offsetSeconds) < abs($1.offsetSeconds) }
    }
}

struct ClockSyncReport: Equatable, Sendable {
    let generatedAt: Date
    let sample: ClockSyncSample?
    let failure: ClockSyncFailure?
    let verdict: ClockSyncVerdict
    let detail: String

    var offsetText: String? {
        sample.map { String(format: "%+.3f s", $0.offsetSeconds) }
    }

    var errorText: String? {
        sample.map { String(format: "±%.3f s", $0.errorSeconds) }
    }

    var serverText: String {
        sample.map { "\($0.host) (\($0.address))" } ?? "time.apple.com"
    }

    var caveat: String {
        String(
            localized:
                "sntp queries an unauthenticated NTP server over the network. The result describes the offset right now and does not show whether automatic time is on; a network can answer with a false time."
        )
    }
}

enum ClockSyncAnalyzer {
    static let warningThreshold = 5.0
    static let errorThreshold = 300.0

    static func report(
        output: String,
        stderr: String = "",
        at now: Date = Date()
    ) -> ClockSyncReport {
        if let sample = SNTPParser.best(in: output) {
            let magnitude = abs(sample.offsetSeconds)
            let verdict: ClockSyncVerdict =
                magnitude > errorThreshold
                ? .farOff : (magnitude > warningThreshold ? .off : .aligned)
            let detail = String(
                format: String(
                    localized: "Clock offset %@ versus %@ (error bound %@)."),
                String(format: "%+.3f s", sample.offsetSeconds), sample.host,
                String(format: "±%.3f s", sample.errorSeconds))
            return ClockSyncReport(
                generatedAt: now, sample: sample, failure: nil, verdict: verdict, detail: detail)
        }
        let failure = ClockSyncFailure.classify(stderr.isEmpty ? output : stderr)
        let detail = String(
            format: String(localized: "NTP probe failed: %@."), failure.text)
        return ClockSyncReport(
            generatedAt: now, sample: nil, failure: failure, verdict: .notMeasured, detail: detail)
    }
}
