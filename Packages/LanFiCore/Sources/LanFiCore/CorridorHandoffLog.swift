import Foundation

/// One monitor reading: the serving network at a moment in time. It lives in
/// `LanFiCore` so pure history analysis (the handoff log, reliability) does not
/// need the app target.
public struct MonitorSample: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public let at: Date
    public let bssid: String
    public let ssid: String
    public let rssi: Int
    public let snr: Int?
    public let channel: Int
    public let band: String
    public let utilization: Int?
    public let security: String

    public init(
        id: UUID = UUID(), at: Date, bssid: String, ssid: String, rssi: Int,
        snr: Int? = nil, channel: Int, band: String, utilization: Int? = nil,
        security: String
    ) {
        self.id = id
        self.at = at
        self.bssid = bssid
        self.ssid = ssid
        self.rssi = rssi
        self.snr = snr
        self.channel = channel
        self.band = band
        self.utilization = utilization
        self.security = security
    }
}

/// One BSSID change in a walk, with what happened around it. The dwell time is
/// how long the Mac stayed on the old BSSID before it moved, so a corridor with
/// a sticky client shows one long dwell instead of steady handoffs.
public struct HandoffStep: Identifiable, Equatable, Sendable {
    public let index: Int
    public let at: Date
    public let fromBSSID: String
    public let toBSSID: String
    public let rssiAtHandoff: Int
    public let rssiAfter: Int
    /// Seconds spent on the old BSSID before this handoff.
    public let dwellSeconds: Int
    /// Gap between the last sample on the old BSSID and the first on the new one.
    public let gapSeconds: Int?

    public init(
        index: Int, at: Date, fromBSSID: String, toBSSID: String, rssiAtHandoff: Int,
        rssiAfter: Int, dwellSeconds: Int, gapSeconds: Int?
    ) {
        self.index = index
        self.at = at
        self.fromBSSID = fromBSSID
        self.toBSSID = toBSSID
        self.rssiAtHandoff = rssiAtHandoff
        self.rssiAfter = rssiAfter
        self.dwellSeconds = dwellSeconds
        self.gapSeconds = gapSeconds
    }

    public var id: Int { index }

    /// The Mac landed on a link that is already too weak to carry traffic.
    public var isWeakLanding: Bool { rssiAfter <= -80 }
    /// The new BSSID is more than 10 dB weaker than the one it replaced.
    public var isDrop: Bool { rssiAfter - rssiAtHandoff <= -10 }
}

/// A handoff log built from the monitor's own samples, so it needs no new
/// recorder. It says what the Mac did, not what a phone would do: Apple's
/// roaming decision starts around −75 dBm, and the log repeats that limit.
public struct CorridorHandoffLog: Equatable, Sendable {
    public let ssid: String
    public let steps: [HandoffStep]
    public let sampleCount: Int
    public let observedSeconds: Int
    /// Gaps longer than a minute with no sample. They are walk pauses, not
    /// measured dropouts, so they are counted apart from the handoffs.
    public let pauseCount: Int

    public init(
        ssid: String, steps: [HandoffStep], sampleCount: Int, observedSeconds: Int,
        pauseCount: Int
    ) {
        self.ssid = ssid
        self.steps = steps
        self.sampleCount = sampleCount
        self.observedSeconds = observedSeconds
        self.pauseCount = pauseCount
    }

    public var isEmpty: Bool { steps.isEmpty }

    /// Median RSSI at the moment of a handoff. A median ignores one odd sample.
    public var typicalHandoffRSSI: Int? {
        guard !steps.isEmpty else { return nil }
        // Lower median: with an even count the weaker handoff wins, so a sticky
        // corridor is not flattered by one strong sample.
        let values = steps.map(\.rssiAtHandoff).sorted()
        return values[(values.count - 1) / 2]
    }

    public static func build(
        samples: [MonitorSample], ssid: String? = nil, pause: TimeInterval = 60
    ) -> CorridorHandoffLog {
        var rows = samples.filter { !$0.bssid.isEmpty }
        if let ssid { rows = rows.filter { $0.ssid == ssid } }
        rows.sort { $0.at < $1.at }
        guard let first = rows.first, let last = rows.last else {
            return CorridorHandoffLog(
                ssid: ssid ?? "", steps: [], sampleCount: 0, observedSeconds: 0, pauseCount: 0)
        }

        var steps: [HandoffStep] = []
        var pauses = 0
        var runStart = first.at
        for index in 1..<max(rows.count, 1) {
            let previous = rows[index - 1]
            let current = rows[index]
            if current.at.timeIntervalSince(previous.at) > pause { pauses += 1 }
            // A different SSID is a new association, not a roam: Apple's
            // handoff rules apply inside one network only. The run restarts so
            // the next step's dwell time is measured on this network.
            if previous.ssid != current.ssid {
                runStart = current.at
                continue
            }
            guard
                previous.bssid.caseInsensitiveCompare(current.bssid) != .orderedSame
            else { continue }
            let gap = current.at.timeIntervalSince(previous.at)
            steps.append(
                HandoffStep(
                    index: steps.count,
                    at: current.at,
                    fromBSSID: previous.bssid,
                    toBSSID: current.bssid,
                    rssiAtHandoff: previous.rssi,
                    rssiAfter: current.rssi,
                    dwellSeconds: max(0, Int(current.at.timeIntervalSince(runStart).rounded())),
                    gapSeconds: gap > 5 ? Int(gap.rounded()) : nil))
            runStart = current.at
        }

        return CorridorHandoffLog(
            // Without a filter the log describes the latest network in the
            // window, so the steps and the title agree.
            ssid: ssid ?? last.ssid,
            steps: steps,
            sampleCount: rows.count,
            observedSeconds: max(0, Int(last.at.timeIntervalSince(first.at).rounded())),
            pauseCount: pauses)
    }
}
