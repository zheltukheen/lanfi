import Foundation
import LanFiCore

/// One plotted reply of the Ping round-trip chart. A lost probe starts a new
/// segment, so the line breaks at a timeout instead of joining the replies
/// across the gap or falling to zero.
struct PingChartPoint: Identifiable, Equatable, Sendable {
    let sequence: Int
    let rttMilliseconds: Double
    let segment: Int

    var id: Int { sequence }
}

enum PingChartSeries {
    static func points(from stats: PingStatistics) -> [PingChartPoint] {
        points(from: stats.samples)
    }

    static func points(from samples: [PingSample]) -> [PingChartPoint] {
        var result: [PingChartPoint] = []
        var segment = 0
        var lastSequence: Int?
        for sample in samples.sorted(by: { $0.sequence < $1.sequence }) {
            guard let rtt = sample.rttMilliseconds else {
                segment += 1
                lastSequence = nil
                continue
            }
            if let lastSequence, sample.sequence != lastSequence + 1 {
                segment += 1
            }
            result.append(
                PingChartPoint(
                    sequence: sample.sequence, rttMilliseconds: rtt, segment: segment))
            lastSequence = sample.sequence
        }
        return result
    }
}
