import Foundation
import LanFiCore

/// End-to-end reading of one MTR report. A loss on an intermediate router is an
/// observation, not a verdict: routers often rate-limit ICMP replies while the
/// target answers every probe. Only the target hop decides the verdict, and a
/// target that never answered leaves the verdict unknown instead of failed.
enum MTRVerdict: Equatable, Sendable {
    case healthy
    case degraded
    case unknown
}

struct MTRSummary: Equatable, Sendable {
    let rounds: Int
    let hopCount: Int
    let targetHop: MTRHop?
    let targetLossPercent: Double?
    let targetReceived: Int
    let targetSent: Int
    let worstIntermediateLossPercent: Double?
    let worstJitterMilliseconds: Double?
    let verdict: MTRVerdict

    init(report: MTRReport) {
        let hops = report.hops.sorted { $0.hop < $1.hop }
        let target = hops.last
        rounds = report.rounds
        hopCount = hops.count
        targetHop = target
        targetReceived = target?.received ?? 0
        targetSent = target?.sent ?? 0
        targetLossPercent = target?.lossPercentIfMeasured
        worstIntermediateLossPercent = hops.dropLast().compactMap(\.lossPercentIfMeasured).max()
        worstJitterMilliseconds = hops.compactMap(\.jitterMilliseconds).max()

        guard let target, target.hasMeasurements, target.received > 0 else {
            verdict = .unknown
            return
        }
        verdict = target.lossPercent > 0 ? .degraded : .healthy
    }

    var hasIntermediateLoss: Bool {
        (worstIntermediateLossPercent ?? 0) > 0
    }

    var hasTargetReply: Bool {
        targetSent > 0 && targetReceived > 0
    }
}

enum MTRText {
    /// `12 %`, or `—` when the hop has no measurements. Unknown loss must not
    /// look like zero loss.
    static func lossPercent(_ value: Double?) -> String {
        guard let value else { return "—" }
        return String(format: "%.0f%%", value)
    }

    static func replies(received: Int, sent: Int) -> String {
        guard sent > 0 else { return "—" }
        return "\(received)/\(sent)"
    }
}

extension MTRReport {
    /// Plain-text table for the active MTR tab: one line per hop with the unit
    /// and the measurement count so the text matches what the table shows.
    var copyText: String {
        var lines = ["LanFi MTR \(host) · \(rounds) rounds", ""]
        for hop in hops {
            let last = ToolkitFormatText.milliseconds(hop.lastMilliseconds)
            let average = ToolkitFormatText.milliseconds(hop.averageMilliseconds)
            let best = ToolkitFormatText.milliseconds(hop.bestMilliseconds)
            let worst = ToolkitFormatText.milliseconds(hop.worstMilliseconds)
            let jitter = ToolkitFormatText.milliseconds(hop.jitterMilliseconds)
            lines.append(
                "\(hop.hop)\t\(hop.address ?? "*")\tloss \(MTRText.lossPercent(hop.lossPercentIfMeasured))\treceived \(hop.received)/\(hop.sent)\tlast \(last)\tavg \(average)\tbest \(best)\tworst \(worst)\tjitter \(jitter)"
            )
        }
        return lines.joined(separator: "\n")
    }
}

/// The millisecond formatting shared with the UI, kept here so copy text can be
/// checked without importing the view layer.
enum ToolkitFormatText {
    static func milliseconds(_ value: Double?) -> String {
        guard let value else { return "—" }
        return String(format: "%.1f ms", value)
    }
}
