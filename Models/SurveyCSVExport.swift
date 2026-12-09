import Foundation

/// One row per measured point, for a spreadsheet or an outside analysis tool.
/// The column order is fixed and the header always names every column, so a
/// consumer can rely on it even when a walk measured nothing optional.
enum SurveyCSVExport {
    static let columns = [
        "recordedAt", "x", "y", "rssi", "ssid", "bssid", "band", "noiseDbm", "snr",
        "downloadMbps", "uploadMbps", "latencyMilliseconds", "responsiveness",
        "jitterMilliseconds", "txRateMbps", "neighborCount", "secondarySignalDbm",
        "lossPercent", "generation", "latitude", "longitude", "measuredAt",
        "failedRequirement", "channel", "coChannelNeighbors", "channelUtilization",
    ]

    static func csv(
        samples: [SurveySample], requirement: SurveyRequirement = .off
    ) -> String {
        let formatter = ISO8601DateFormatter()
        var lines = [columns.joined(separator: ",")]
        for sample in samples {
            let judgement =
                requirement.isEnabled
                ? SurveyValidator.judge(sample, requirement: requirement) : nil
            let values: [String] = [
                formatter.string(from: sample.recordedAt),
                number(sample.x),
                number(sample.y),
                "\(sample.rssi)",
                sample.ssid,
                sample.bssid,
                sample.band?.label ?? "",
                sample.noiseDbm.map(String.init) ?? "",
                sample.noiseDbm.map { "\(sample.rssi - $0)" } ?? "",
                optionalNumber(sample.downloadMbps),
                optionalNumber(sample.uploadMbps),
                optionalNumber(sample.latencyMilliseconds),
                optionalNumber(sample.responsiveness),
                optionalNumber(sample.jitterMilliseconds),
                optionalNumber(sample.txRateMbps),
                sample.neighborCount.map(String.init) ?? "",
                sample.secondarySignalDbm.map(String.init) ?? "",
                optionalNumber(sample.lossPercent),
                sample.generation?.label ?? "",
                optionalNumber(sample.latitude),
                optionalNumber(sample.longitude),
                sample.measuredAt.map { formatter.string(from: $0) } ?? "",
                judgement?.reasons.joined(separator: "; ") ?? "",
                sample.channel.map(String.init) ?? "",
                sample.coChannelNeighbors.map(String.init) ?? "",
                sample.channelUtilization.map(String.init) ?? "",
            ]
            lines.append(values.map(escape).joined(separator: ","))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// Comma, quote and line break are the only characters a CSV field must
    /// escape; a double quote is doubled inside a quoted field.
    static func escape(_ value: String) -> String {
        guard value.contains(where: { $0 == "," || $0 == "\"" || $0 == "\n" || $0 == "\r" })
        else { return value }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }

    private static func number(_ value: Double) -> String {
        String(format: "%.4f", locale: Locale(identifier: "en_US_POSIX"), value)
    }

    private static func optionalNumber(_ value: Double?) -> String {
        value.map(number) ?? ""
    }
}
