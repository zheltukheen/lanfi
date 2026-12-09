import Foundation
import LanFiCore

struct CaptureProfile: Codable, Identifiable, Equatable {
    let id: UUID
    var name: String
    var interfaceName: String
    var duration: Int
    var monitorMode: Bool
    var filter: String
    var channel: Int? = nil
    /// Channels of interest, e.g. 1,6,11 or every channel of a band. macOS
    /// hops across channels while in monitor mode, so the interface is only
    /// pinned when exactly one channel is listed.
    var channels: [Int]? = nil
    /// Size cap and frame slicing for this profile.
    var limits: CaptureLimits? = nil
    /// Dwell per channel when the profile lists more than one.
    var dwellMilliseconds: Int? = nil
    /// Keep only preferred scanning channels in the 6 GHz band.
    var sixGHzPreferredOnly: Bool? = nil

    /// The single channel the capture would pin, if the profile describes one.
    var pinnedChannel: Int? {
        if let channels { return channels.count == 1 ? channels.first : nil }
        return channel
    }

    var channelListLabel: String {
        guard let channels, !channels.isEmpty else { return "Auto" }
        return channels.map(String.init).joined(separator: ",")
    }

    static func new(
        name: String, interfaceName: String, duration: Int, monitorMode: Bool, filter: String,
        channel: Int? = nil, channels: [Int]? = nil,
        limits: CaptureLimits? = nil, dwellMilliseconds: Int? = nil,
        sixGHzPreferredOnly: Bool? = nil
    ) -> CaptureProfile {
        CaptureProfile(
            id: UUID(), name: name, interfaceName: interfaceName, duration: duration,
            monitorMode: monitorMode, filter: filter, channel: channel, channels: channels,
            limits: limits, dwellMilliseconds: dwellMilliseconds,
            sixGHzPreferredOnly: sixGHzPreferredOnly
        )
    }

    /// Parses "1, 6, 11" into unique in-range channel numbers.
    static func parseChannels(_ text: String) -> [Int] {
        var seen = Set<Int>()
        return
            text
            .split(whereSeparator: { $0 == "," || $0 == ";" || $0 == " " })
            .compactMap { Int($0) }
            .filter { (1...233).contains($0) && seen.insert($0).inserted }
    }

    static func channels(
        for bands: Set<WiFiBand>, available: [SupportedChannel], pscOnly: Bool = false
    ) -> [Int] {
        var seen = Set<Int>()
        return
            available
            .filter { channel in
                guard bands.contains(channel.band) else { return false }
                guard pscOnly, channel.band == .band6 else { return true }
                return ScanChannelRegulation.isPrimaryScanningChannel(
                    band: channel.band, channel: channel.channel)
            }
            .map(\.channel)
            .sorted()
            .filter { seen.insert($0).inserted }
    }
}

final class CaptureProfileStore {
    private let store: PreferencesJSON<[CaptureProfile]>
    init(defaults: UserDefaults = .standard) {
        store = PreferencesJSON(.captureProfiles, defaults: defaults)
    }

    func load() -> [CaptureProfile] { store.load() ?? [] }

    func save(_ profiles: [CaptureProfile]) { store.save(profiles) }
}
