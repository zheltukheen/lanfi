import Foundation
import LanFiCore

/// The persisted manual window for a heatmap layer.
typealias SurveyHeatRange = LanFiCore.AppSettings.SurveyHeatRange

/// G9: the survey heatmap paints more than one reading. Signal, noise floor and
/// SNR come from the walk; AP count and interference are computed from the
/// placed APs, because a walk records one serving level per point and cannot
/// know how many radios were audible there.
enum SurveyHeatLayer: String, CaseIterable, Identifiable {
    case signal
    case noise
    case snr
    case apCount
    case interference
    case band
    case throughput
    case latency
    /// G9 residue: points that fail the survey requirement, painted from the
    /// nearest survey point instead of being interpolated into a fake gradient.
    case issues
    /// The 802.11 generation the serving radio advertised, as a category.
    case generation
    /// Upload rate measured at a point.
    case upload
    /// networkQuality's round trips per minute.
    case responsiveness
    /// Mean absolute RTT difference from gateway pings.
    case jitter
    /// The connected interface's transmit rate.
    case txRate
    /// Other BSSIDs heard at or above the AP-count threshold.
    case neighbors
    /// The strongest other BSSID heard at a point, not the serving one.
    case secondarySignal
    /// Packet loss from the gateway pings taken at a point.
    case packetLoss
    /// Other BSSIDs heard at a point on the serving radio's own channel: the
    /// overlap that makes a clean level still feel slow.
    case coChannel
    /// Estimated airtime already used on the serving channel, in percent. The
    /// data was recorded for the CSV and the Channels report; this layer puts
    /// it on the plan, because a clean level on a busy channel still feels slow.
    case channelLoad

    var id: String { rawValue }

    var title: String {
        switch self {
        case .signal: return String(localized: "Signal")
        case .noise: return String(localized: "Noise floor")
        case .snr: return String(localized: "SNR")
        case .apCount: return String(localized: "AP count")
        case .interference: return String(localized: "Interference")
        case .band: return String(localized: "Band")
        case .throughput: return String(localized: "Throughput")
        case .latency: return String(localized: "Latency")
        case .issues: return String(localized: "Issues")
        case .generation: return String(localized: "PHY mode")
        case .upload: return String(localized: "Upload")
        case .responsiveness: return String(localized: "Responsiveness")
        case .jitter: return String(localized: "Jitter")
        case .txRate: return String(localized: "Tx rate")
        case .neighbors: return String(localized: "Neighbors")
        case .secondarySignal: return String(localized: "Secondary signal")
        case .packetLoss: return String(localized: "Packet loss")
        case .coChannel: return String(localized: "Co-channel")
        case .channelLoad: return String(localized: "Channel load")
        }
    }

    /// Unit printed at the end of the legend; empty for a count or a category.
    var unit: String {
        switch self {
        case .signal, .noise, .secondarySignal: return "dBm"
        case .snr, .interference: return "dB"
        case .apCount, .band: return ""
        case .throughput, .upload, .txRate: return "Mbps"
        case .latency, .jitter: return "ms"
        case .packetLoss, .channelLoad: return "%"
        case .responsiveness: return "RPM"
        case .issues, .generation, .neighbors, .coChannel: return ""
        }
    }

    /// Whether a larger number is a better network. The ramp is red → green in
    /// that direction, so noise, latency and issues have to be reversed: a
    /// quiet floor and a short round trip are the good end.
    var higherIsBetter: Bool {
        switch self {
        case .signal, .snr, .apCount, .interference, .band, .throughput, .generation,
            .upload, .responsiveness, .txRate, .secondarySignal:
            return true
        case .noise, .latency, .issues, .jitter, .neighbors, .packetLoss, .coChannel,
            .channelLoad:
            return false
        }
    }

    /// Fixed palette window for a layer whose range is known; nil when the
    /// survey's own readings decide it.
    var fixedScale: HeatPalette.Scale? {
        switch self {
        case .signal, .noise, .snr, .throughput, .latency, .upload, .responsiveness,
            .jitter, .txRate, .secondarySignal, .packetLoss, .channelLoad:
            return nil
        case .neighbors: return HeatPalette.Scale(lower: 0, upper: 6)
        case .coChannel: return HeatPalette.Scale(lower: 0, upper: 4)
        case .apCount: return HeatPalette.Scale(lower: 0, upper: 4)
        case .interference: return HeatPalette.Scale(lower: 0, upper: 30)
        // The categorical band cells hold a `WiFiBand` raw value.
        case .band: return HeatPalette.Scale(lower: 1, upper: 3)
        case .issues: return HeatPalette.Scale(lower: 0, upper: 1)
        case .generation: return nil
        }
    }

    /// The window used when a layer has no reading at all yet. It must be in
    /// the layer's own unit: handing latency to the dBm ramp put every value at
    /// the green end.
    var fallbackScale: HeatPalette.Scale {
        switch self {
        case .signal, .noise, .secondarySignal: return .standard
        case .snr: return HeatPalette.Scale(lower: 0, upper: 40)
        case .throughput, .upload: return HeatPalette.Scale(lower: 0, upper: 1_000)
        case .latency: return HeatPalette.Scale(lower: 0, upper: 200)
        case .responsiveness: return HeatPalette.Scale(lower: 0, upper: 2_000)
        case .jitter: return HeatPalette.Scale(lower: 0, upper: 100)
        case .packetLoss, .channelLoad: return HeatPalette.Scale(lower: 0, upper: 100)
        case .txRate: return HeatPalette.Scale(lower: 0, upper: 1_200)
        case .apCount: return HeatPalette.Scale(lower: 0, upper: 4)
        case .interference: return HeatPalette.Scale(lower: 0, upper: 30)
        case .band: return HeatPalette.Scale(lower: 1, upper: 3)
        case .issues: return HeatPalette.Scale(lower: 0, upper: 1)
        case .generation: return HeatPalette.Scale(lower: 0, upper: 7)
        case .neighbors: return HeatPalette.Scale(lower: 0, upper: 6)
        case .coChannel: return HeatPalette.Scale(lower: 0, upper: 4)
        }
    }

    /// The narrowest window worth drawing for a layer with only a few points.
    var minimumSpan: Double {
        switch self {
        case .signal, .noise, .secondarySignal: return 20
        case .snr: return 10
        case .throughput, .upload: return 100
        case .latency: return 50
        case .responsiveness: return 100
        case .jitter: return 20
        case .txRate: return 100
        default: return 10
        }
    }

    /// One cell's value as the user reads it. The hover readout, the legend and
    /// any future tooltip share it, so a value never appears with two units.
    func reading(_ value: Int) -> String {
        switch self {
        case .signal, .noise, .secondarySignal: return "\(value) dBm"
        case .snr, .interference: return "\(value) dB"
        case .throughput, .upload, .txRate: return "\(value) Mbps"
        case .latency, .jitter: return "\(value) ms"
        case .packetLoss, .channelLoad: return "\(value) %"
        case .responsiveness: return "\(value) RPM"
        case .apCount, .neighbors, .coChannel: return "\(value)"
        case .band: return bandLegendTitle(WiFiBand(rawValue: value) ?? .unknown)
        case .generation: return WiFiStandard(rawValue: value)?.label ?? "—"
        case .issues:
            return value == 0 ? String(localized: "Pass") : String(localized: "Issue")
        }
    }

    /// The lowest meaningful reading for a layer whose unit cannot be
    /// negative, so a window around two small values does not print a negative
    /// rate or round-trip time.
    var lowerBound: Double? {
        switch self {
        case .throughput, .upload, .latency, .responsiveness, .jitter, .txRate, .packetLoss,
            .channelLoad:
            return 0
        default: return nil
        }
    }

    /// One scale for every surface: a fixed window where the layer has one,
    /// otherwise the readings' own window, otherwise the layer fallback.
    func scale(from values: [Int]) -> HeatPalette.Scale {
        if let fixedScale { return fixedScale }
        guard !values.isEmpty else { return fallbackScale }
        let resolved: HeatPalette.Scale
        if !clampsToDbmRange, values.count < 4,
            let window = HeatPalette.window(values, minimumSpan: minimumSpan)
        {
            resolved = window
        } else {
            resolved = HeatPalette.measured(values, clampToDbm: clampsToDbmRange)
        }
        guard let lowerBound, resolved.lower < lowerBound else { return resolved }
        return HeatPalette.Scale(
            lower: lowerBound, upper: max(resolved.upper, lowerBound + minimumSpan))
    }

    /// Only a received-power window belongs in the dBm ramp range.
    var clampsToDbmRange: Bool {
        self == .signal || self == .noise || self == .secondarySignal
    }

    var isMeasured: Bool {
        switch self {
        case .signal, .noise, .snr, .throughput, .latency, .issues, .generation, .upload,
            .responsiveness, .jitter, .txRate, .neighbors, .secondarySignal, .packetLoss,
            .coChannel, .channelLoad:
            return true
        case .apCount, .interference, .band: return false
        }
    }

    /// Whether the layer draws through walls. Noise, SNR, a measured rate, a
    /// round trip and a requirement verdict are not received power, so the
    /// legend must not claim a wall loss for them.
    var appliesWallLoss: Bool {
        switch self {
        case .signal, .apCount, .interference: return true
        case .noise, .snr, .band, .throughput, .latency, .issues, .generation, .upload,
            .responsiveness, .jitter, .txRate, .neighbors, .secondarySignal, .packetLoss,
            .coChannel, .channelLoad:
            return false
        }
    }

    /// A categorical layer paints one colour per band instead of a ramp. Its
    /// cell value is the `WiFiBand` raw value, not a measurement.
    var isCategorical: Bool { self == .band || self == .generation }

    var legendStyle: SurveyHeatLegendStyle {
        switch self {
        case .band: return .bandSwatches
        case .generation: return .generationSwatches
        case .issues: return .passIssue
        default: return .ramp
        }
    }

    static let categoricalBands: [WiFiBand] = [.band24, .band5, .band6]

    /// Maps the band string a placed AP stores ("2.4GHz", "5GHz", "6GHz") to
    /// its raw value; anything else paints as "other".
    static func bandIndex(forAccessPointBand band: String) -> Int {
        switch band {
        case "2.4GHz": return WiFiBand.band24.rawValue
        case "5GHz": return WiFiBand.band5.rawValue
        case "6GHz": return WiFiBand.band6.rawValue
        default: return WiFiBand.unknown.rawValue
        }
    }

    /// APs at or above this level count as covering a cell.
    static let apCountThresholdDbm = -70

    /// A radio at or above this level shares the air with the serving one. It
    /// is the usual clear-channel-assessment sensitivity, lower than the AP
    /// count threshold because a weak neighbour still takes airtime.
    static let coChannelThresholdDbm = -82

    /// One survey point's reading for this layer, or nil when that point did not
    /// measure it (a walk with no noise floor has no SNR either).
    static func measuredValue(
        _ sample: SurveySample, layer: SurveyHeatLayer,
        requirement: SurveyRequirement? = nil
    ) -> Int? {
        switch layer {
        case .signal: return sample.rssi
        case .noise: return sample.noiseDbm
        case .snr: return sample.noiseDbm.map { sample.rssi - $0 }
        case .band: return sample.band?.rawValue
        case .throughput: return sample.downloadMbps.map { Int($0.rounded()) }
        case .upload: return sample.uploadMbps.map { Int($0.rounded()) }
        case .responsiveness: return sample.responsiveness.map { Int($0.rounded()) }
        case .jitter: return sample.jitterMilliseconds.map { Int($0.rounded()) }
        case .txRate: return sample.txRateMbps.map { Int($0.rounded()) }
        case .neighbors: return sample.neighborCount
        case .secondarySignal: return sample.secondarySignalDbm
        case .packetLoss: return sample.lossPercent.map { Int($0.rounded()) }
        case .coChannel: return sample.coChannelNeighbors
        case .channelLoad: return sample.channelUtilization
        case .latency: return sample.latencyMilliseconds.map { Int($0.rounded()) }
        case .issues:
            guard let requirement, requirement.isEnabled else { return nil }
            return SurveyValidator.judge(sample, requirement: requirement).isFailure ? 1 : 0
        case .generation: return sample.generation?.rawValue
        case .apCount, .interference: return nil
        }
    }
}

enum SurveyHeatLegendStyle: Equatable, Sendable {
    case ramp
    case bandSwatches
    case generationSwatches
    /// Green pass / red issue instead of a continuous ramp.
    case passIssue
}

/// Why a layer has nothing to draw. The legend and the picker both read this
/// instead of leaving a blank plan with no explanation.
enum SurveyHeatAvailability: Equatable, Sendable {
    case available
    case needsSurveyPoints
    case needsPlacedAccessPoints
    case measuredModeOnly
    case predictiveModeOnly
    case needsRequirement

    var isAvailable: Bool { self == .available }

    var explanation: String? {
        switch self {
        case .available: return nil
        case .needsSurveyPoints:
            return String(localized: "Record survey points to see this layer.")
        case .needsPlacedAccessPoints:
            return String(localized: "Place an access point to predict this layer.")
        case .measuredModeOnly:
            return String(localized: "This layer is only available in measured mode.")
        case .predictiveModeOnly:
            return String(
                localized: "This layer needs predictive mode and a placed access point.")
        case .needsRequirement:
            return String(localized: "Enable a survey requirement to judge issues.")
        }
    }
}

/// The survey state a layer's availability is judged against, kept small so a
/// test can build one without a view or a project.
struct SurveyHeatContext: Equatable, Sendable {
    var isPredictive: Bool
    var samples: [SurveySample]
    var accessPointCount: Int
    var requirement: SurveyRequirement
    var hasThroughputCurve: Bool

    func measuredCount(for layer: SurveyHeatLayer) -> Int {
        samples.filter {
            SurveyHeatLayer.measuredValue($0, layer: layer, requirement: requirement) != nil
        }.count
    }
}

extension SurveyHeatLayer {
    func availability(in context: SurveyHeatContext) -> SurveyHeatAvailability {
        switch self {
        case .signal:
            if context.isPredictive {
                return context.accessPointCount > 0 ? .available : .needsPlacedAccessPoints
            }
            return context.samples.isEmpty ? .needsSurveyPoints : .available
        case .noise, .snr, .latency, .generation, .upload, .responsiveness, .jitter,
            .txRate, .neighbors, .secondarySignal, .packetLoss, .coChannel, .channelLoad:
            if context.isPredictive { return .measuredModeOnly }
            return context.measuredCount(for: self) > 0 ? .available : .needsSurveyPoints
        case .throughput:
            if context.isPredictive {
                guard context.accessPointCount > 0 else { return .needsPlacedAccessPoints }
                return context.hasThroughputCurve ? .available : .needsSurveyPoints
            }
            return context.measuredCount(for: self) > 0 ? .available : .needsSurveyPoints
        case .band:
            if context.isPredictive {
                return context.accessPointCount > 0 ? .available : .needsPlacedAccessPoints
            }
            return context.samples.isEmpty ? .needsSurveyPoints : .available
        case .apCount, .interference:
            guard context.isPredictive else { return .predictiveModeOnly }
            return context.accessPointCount > 0 ? .available : .needsPlacedAccessPoints
        case .issues:
            guard context.requirement.isEnabled else { return .needsRequirement }
            if context.isPredictive { return .measuredModeOnly }
            return context.samples.isEmpty ? .needsSurveyPoints : .available
        }
    }
}

/// Derived readings that need every placed AP's predicted level at a point.
enum SurveyHeatMetrics {
    static func accessPointCount(
        _ predictions: [SurveyPredictor.Prediction],
        thresholdDbm: Int = SurveyHeatLayer.apCountThresholdDbm
    ) -> Int {
        predictions.filter { $0.rssi >= thresholdDbm }.count
    }

    /// Serving power over the sum of every other AP at the same point, capped at
    /// 40 dB so a clean cell prints a readable ceiling instead of an arbitrary
    /// large number. One AP means no interference at all.
    static func interferenceDb(_ predictions: [SurveyPredictor.Prediction]) -> Int? {
        guard !predictions.isEmpty else { return nil }
        let powers = predictions.map { pow(10, Double($0.rssi) / 10) }.sorted(by: >)
        let interference = powers.dropFirst().reduce(0, +)
        guard interference > 0 else { return 40 }
        return min(40, Int((10 * log10(powers[0] / interference)).rounded()))
    }
}
