import Foundation

/// Target Wake Time information from the TWT element (element 216).
///
/// A beacon carries only a **broadcast** TWT element: the schedules the AP
/// offers to every client in the BSS. An individual agreement is negotiated
/// between one client and the AP, so no scan can see who wakes when. This type
/// therefore reports schedules and membership rules, never client behaviour.
public struct TWTSchedule: Equatable, Sendable {

    /// One Broadcast TWT Parameter Set field: nine octets in 802.11ax, twelve
    /// when the 802.11be Restricted TWT Traffic Info is present.
    public struct BroadcastSet: Equatable, Sendable {
        public let id: Int
        /// 0–3 from 802.11ax, 4 for a Restricted TWT schedule in 802.11be.
        public let recommendation: Int
        public let wakeIntervalMicroseconds: Int?
        public let minimumWakeDurationMicroseconds: Int
        /// `true` when the AP keeps the schedule until it is terminated.
        public let persistsIndefinitely: Bool
        /// Number of beacon intervals the schedule lasts, when it is bounded.
        public let persistenceBeaconIntervals: Int?
        public let triggerEnabled: Bool
        public let unannounced: Bool

        public var isRestricted: Bool { recommendation == 4 }
    }

    public let broadcastSchedules: [BroadcastSet]
    /// True when the element describes an individual setup instead of a
    /// broadcast schedule.
    public let individualOnly: Bool
    /// TWT Required from HE Operation, when that element is present.
    public let requiresTWT: Bool?

    public init(
        broadcastSchedules: [BroadcastSet],
        individualOnly: Bool,
        requiresTWT: Bool?
    ) {
        self.broadcastSchedules = broadcastSchedules
        self.individualOnly = individualOnly
        self.requiresTWT = requiresTWT
    }

    public static func parse(elements: [InformationElement]) -> TWTSchedule? {
        let he =
            elements
            .first { element in
                guard element.elementId == 255, let bytes = Data(elementHex: element.rawHex) else {
                    return false
                }
                return bytes.first == 36
            }
            .flatMap { HEOperationInfo.parse(elementRawHex: $0.rawHex) }

        guard
            let element = elements.first(where: { $0.elementId == 216 }),
            let data = Data(elementHex: element.rawHex),
            let control = data.first
        else {
            // No TWT element: HE Operation can still require TWT.
            guard let he else { return nil }
            return TWTSchedule(broadcastSchedules: [], individualOnly: false, requiresTWT: he.twtRequired)
        }

        // Control bit 3 is the Broadcast bit (Negotiation Type bit 1).
        let isBroadcast = control & 0x08 != 0
        let durationUnit: Int = control & 0x20 != 0 ? 1024 : 256

        guard isBroadcast else {
            return TWTSchedule(
                broadcastSchedules: [], individualOnly: true, requiresTWT: he?.twtRequired)
        }

        var schedules: [BroadcastSet] = []
        var offset = 1
        while offset + 9 <= data.count {
            let requestType =
                UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
            let lastSet = requestType & 0x0020 != 0
            let recommendation = Int((requestType >> 7) & 0x0007)
            let exponent = Int((requestType >> 10) & 0x001F)
            let trigger = requestType & 0x0010 != 0
            let unannounced = requestType & 0x0040 != 0
            let mantissa =
                UInt16(data[offset + 5]) | (UInt16(data[offset + 6]) << 8)
            let info =
                UInt16(data[offset + 7]) | (UInt16(data[offset + 8]) << 8)
            let restricted = info & 0x0001 != 0
            let id = Int((info >> 3) & 0x001F)
            let persistence = Int((info >> 8) & 0x00FF)

            schedules.append(
                BroadcastSet(
                    id: id,
                    recommendation: recommendation,
                    wakeIntervalMicroseconds: mantissa == 0 ? nil : Int(mantissa) << exponent,
                    minimumWakeDurationMicroseconds: Int(data[offset + 4]) * durationUnit,
                    persistsIndefinitely: persistence == 255,
                    persistenceBeaconIntervals: persistence == 255 ? nil : persistence + 1,
                    triggerEnabled: trigger,
                    unannounced: unannounced
                ))

            // A Restricted TWT set adds three octets of traffic info.
            offset += restricted ? 12 : 9
            if lastSet { break }
        }

        return TWTSchedule(
            broadcastSchedules: schedules, individualOnly: false, requiresTWT: he?.twtRequired)
    }
}
