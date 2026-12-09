import Foundation

/// One channel's slice of the walk: how many points were recorded on it, how
/// strong they were and how many failed the requirement. A per-channel report
/// answers "which channel should the building use" with measured numbers
/// instead of a per-band average that hides a busy 5 GHz channel.
struct SurveyChannelSummary: Equatable, Identifiable, Sendable {
    let band: WiFiBand?
    let channel: Int
    let sampleCount: Int
    let averageRSSI: Int?
    let weakestRSSI: Int?
    let failingCount: Int
    /// Mean estimated airtime load on this channel, in percent. Nil when no
    /// point on the channel stored it.
    let averageUtilization: Int?

    var id: String { "\(band?.rawValue ?? -1)-\(channel)" }

    var bandTitle: String { band?.label ?? "—" }

    /// "−64 dBm average · 3 failing"
    var detail: String {
        guard let averageRSSI else { return String(localized: "No points") }
        var parts = [String(format: String(localized: "%lld dBm average"), averageRSSI)]
        if failingCount > 0 {
            parts.append(String(format: String(localized: "%lld failing"), failingCount))
        }
        if let averageUtilization {
            parts.append(
                String(format: String(localized: "%lld%% average load"), averageUtilization))
        }
        return parts.joined(separator: " · ")
    }
}

enum SurveyChannelReport {
    /// Points grouped by band and channel, sorted by band and then channel.
    /// Points recorded before the channel was stored are counted separately
    /// instead of being dropped silently.
    static func summaries(project: SurveyProject) -> [SurveyChannelSummary] {
        var groups: [String: [SurveySample]] = [:]
        for sample in project.samples {
            guard let channel = sample.channel else { continue }
            let key = "\(sample.band?.rawValue ?? -1)-\(channel)"
            groups[key, default: []].append(sample)
        }
        return groups.values.map { samples in
            let first = samples[0]
            let values = samples.map(\.rssi)
            let failing =
                project.requirement.isEnabled
                ? samples.filter {
                    SurveyValidator.judge($0, requirement: project.requirement).isFailure
                }.count
                : 0
            let loads = samples.compactMap(\.channelUtilization)
            return SurveyChannelSummary(
                band: first.band,
                channel: first.channel ?? 0,
                sampleCount: samples.count,
                averageRSSI: Int((Double(values.reduce(0, +)) / Double(values.count)).rounded()),
                weakestRSSI: values.min(),
                failingCount: failing,
                averageUtilization: loads.isEmpty
                    ? nil
                    : Int((Double(loads.reduce(0, +)) / Double(loads.count)).rounded()))
        }
        .sorted {
            let left = $0.band?.rawValue ?? -1
            let right = $1.band?.rawValue ?? -1
            if left != right { return left < right }
            return $0.channel < $1.channel
        }
    }

    /// Points without a channel, so the report can say how much of the walk it
    /// could not group.
    static func unrecordedCount(project: SurveyProject) -> Int {
        project.samples.filter { $0.channel == nil }.count
    }
}
