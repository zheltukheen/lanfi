import Foundation
import LanFiCore

enum WiFiBand: Int, Codable, Hashable, CaseIterable {
    case unknown = 0
    case band24 = 1
    case band5 = 2
    case band6 = 3

    var label: String {
        switch self {
        case .band24: return "2.4GHz"
        case .band5: return "5GHz"
        case .band6: return "6GHz"
        case .unknown: return "Other"
        }
    }

    var sortOrder: Int { rawValue }

    /// Parses the technical label used by the CSV, the report and the inspector.
    static func from(label: String) -> WiFiBand? {
        switch label {
        case "2.4GHz": return .band24
        case "5GHz": return .band5
        case "6GHz": return .band6
        default: return nil
        }
    }
}

enum WiFiStandard: Int, Codable, Hashable, CaseIterable {
    case unknown = 0
    case mode11b = 1
    case mode11a = 2
    case mode11g = 3
    case mode11n = 4
    case mode11ac = 5
    case mode11ax = 6
    case mode11be = 7

    var label: String {
        switch self {
        case .mode11b: return "11b"
        case .mode11a: return "11a"
        case .mode11g: return "11g"
        case .mode11n: return "11n"
        case .mode11ac: return "11ac"
        case .mode11ax: return "11ax"
        case .mode11be: return "11be"
        case .unknown: return "-"
        }
    }

    var sortOrder: Int { rawValue }
}

/// The band's display name. The legend, the spectrum lanes and a band chip each
/// carried their own copy of this switch, and only one of them was localized.
func bandLegendTitle(_ band: WiFiBand) -> String {
    switch band {
    case .band24: return String(localized: "2.4 GHz")
    case .band5: return String(localized: "5 GHz")
    case .band6: return String(localized: "6 GHz")
    case .unknown: return String(localized: "Other")
    }
}

struct NetworkModel: Identifiable, Equatable, Codable {
    let id: String

    // Core fields
    let bssid: String
    let ssid: String
    let band: WiFiBand
    let channel: Int
    let channelWidthMHz: Int
    let generation: WiFiStandard
    let security: String
    let vendor: String
    let apName: String?
    let mode: String
    let signal: Int
    let noise: Int?
    let snr: Int?

    // Optional fields
    let basicRates: [Double]?
    let minBasicRate: Double?
    let maxBasicRate: Double?
    let minRate: Double?
    let maxRate: Double?
    let centerFrequency: Int?
    let channelUtilization: Int?
    let beaconInterval: Int?
    let beaconRate: Double?
    let beaconAirtime: Double?
    let beaconMode: String?
    let countryCode: String?
    let fastTransition: Bool?
    let protectionMode: String?
    let stations: Int?
    let clients: Int?
    let streams: Int?
    let type: String?
    let wps: String?
    let wpsEnabled: Bool?
    let pmfRequired: Bool?
    let ieCount: Int?
    let ieTotalLength: Int?
    let ratesEstimated: Bool
    let informationElements: [InformationElement]

    // Runtime metrics
    let count: Int
    let firstSeen: Date?
    let lastSeen: Date?

    var seen: Int {
        guard let lastSeen else { return 0 }
        let seconds = Int(Date().timeIntervalSince(lastSeen))
        return max(0, seconds)
    }

    var uptimeSeconds: Int? {
        guard let firstSeen else { return nil }
        let seconds = Int(Date().timeIntervalSince(firstSeen))
        return max(0, seconds)
    }

    var bandLabel: String { band.label }

    /// Channels advertised in the AP's Country IE (IE 7), if present.
    var countryIEChannels: [Int] {
        var channels: [Int] = []
        for element in informationElements where element.name == "Country" {
            for line in element.detailLines {
                guard let range = line.range(of: "Country Info: Channels ") else { continue }
                let suffix = line[range.upperBound...]
                let parts = suffix.components(separatedBy: " to ")
                guard parts.count == 2, let first = Int(parts[0]),
                    let last = Int(parts[1].split(separator: ":").first ?? "")
                else { continue }
                channels.append(contentsOf: first...max(first, last))
            }
        }
        return Array(Set(channels)).sorted()
    }

    /// Model / model number advertised in WPS or vendor information elements.
    var routerModel: String? {
        for element in informationElements {
            for line in element.detailLines {
                if line.hasPrefix("Model: ") {
                    return String(line.dropFirst("Model: ".count))
                }
                if line.hasPrefix("Model Number: ") {
                    return String(line.dropFirst("Model Number: ".count))
                }
            }
        }
        return nil
    }

    var channelWidthLabel: String {
        channelWidthMHz > 0 ? "\(channelWidthMHz)" : "-"
    }

    var generationLabel: String { generation.label }

    var maxRateLabel: String {
        guard let maxRate, maxRate > 0 else { return "-" }
        return String(format: "%.0f", maxRate)
    }

    var minRateLabel: String {
        guard let minRate, minRate > 0 else { return "-" }
        return String(format: "%.0f", minRate)
    }

    var maxBasicRateLabel: String {
        guard let maxBasicRate, maxBasicRate > 0 else { return "-" }
        return String(format: "%.0f", maxBasicRate)
    }

    var minBasicRateLabel: String {
        guard let minBasicRate, minBasicRate > 0 else { return "-" }
        return String(format: "%.0f", minBasicRate)
    }

    var basicRatesLabel: String {
        guard let basicRates, !basicRates.isEmpty else { return "-" }
        let values = basicRates.map { String(format: "%.0f", $0) }
        return values.joined(separator: ", ")
    }

    var centerFrequencyLabel: String {
        guard let centerFrequency else { return "-" }
        return "\(centerFrequency)"
    }

    var noiseLabel: String {
        guard let noise else { return "-" }
        return "\(noise)"
    }

    var snrLabel: String {
        guard let snr else { return "-" }
        return "\(snr)"
    }

    var wideChannelLabel: String {
        channelWidthMHz >= 80 ? "Yes" : "No"
    }

    /// 5 GHz channels that require DFS/CAC in most regulatory domains.
    var isDFSChannel: Bool {
        band == .band5 && (52...144).contains(channel)
    }

    /// 6 GHz Preferred Scanning Channels: the 20 MHz channels an active scan
    /// probes first, and therefore the ones an AP must use to stay findable.
    static let preferredScanningChannels6GHz: Set<Int> = [
        5, 21, 37, 53, 69, 85, 101, 117, 133, 149, 165, 181, 197, 213, 229,
    ]

    var isPreferredScanningChannel: Bool {
        band == .band6 && Self.preferredScanningChannels6GHz.contains(channel)
    }

    /// Beacon airtime as a share of the channel's airtime, in percent.
    /// `beaconAirtime` is milliseconds per second, so the percentage is /10.
    var ssidOverheadPercent: Double? {
        guard let beaconAirtime, beaconAirtime > 0 else { return nil }
        return min(100, beaconAirtime / 10)
    }

    /// Primary channel centre frequency in MHz, derived from the channel plan.
    var frequencyMHz: Int? {
        if let centerFrequency { return centerFrequency }
        guard channel > 0 else { return nil }
        switch band {
        case .band24: return channel == 14 ? 2484 : 2407 + channel * 5
        case .band5: return 5000 + channel * 5
        case .band6: return 5950 + channel * 5
        case .unknown: return nil
        }
    }

    var displaySSID: String {
        ssid.isEmpty ? "<Hidden>" : ssid
    }

    var displayName: String {
        if !ssid.isEmpty { return ssid }
        if !bssid.isEmpty { return bssid }
        return "<Hidden>"
    }
}

extension NetworkModel {
    /// Convenience initializer for offline imports, CLI and fixtures.
    init(
        summaryID: String,
        bssid: String,
        ssid: String,
        band: WiFiBand,
        channel: Int,
        widthMHz: Int = 0,
        generation: WiFiStandard = .unknown,
        security: String,
        signal: Int,
        noise: Int? = nil,
        vendor: String = "-",
        wps: String? = nil,
        wpsEnabled: Bool? = nil,
        informationElements: [InformationElement] = []
    ) {
        self.init(
            id: summaryID, bssid: bssid, ssid: ssid, band: band, channel: channel,
            channelWidthMHz: widthMHz, generation: generation, security: security,
            vendor: vendor, apName: nil, mode: "Infrastructure", signal: signal,
            noise: noise, snr: nil, basicRates: nil, minBasicRate: nil,
            maxBasicRate: nil, minRate: nil, maxRate: nil, centerFrequency: nil,
            channelUtilization: nil, beaconInterval: nil, beaconRate: nil,
            beaconAirtime: nil, beaconMode: nil, countryCode: nil,
            fastTransition: nil, protectionMode: nil, stations: nil, clients: nil,
            streams: nil, type: nil, wps: wps, wpsEnabled: wpsEnabled, pmfRequired: nil,
            ieCount: nil, ieTotalLength: nil, ratesEstimated: false,
            informationElements: informationElements, count: 1, firstSeen: Date(), lastSeen: Date()
        )
    }
}
