import Foundation

/// One IEEE 802.11 Neighbor Report element (Element ID 52, 802.11k).
public struct NeighborReport: Equatable, Sendable {
    public struct Subelement: Equatable, Sendable {
        public let id: UInt8
        public let data: [UInt8]
    }

    public let bssid: String
    public let bssidInfo: UInt32
    public let operatingClass: UInt8
    public let channelNumber: UInt8
    public let phyType: UInt8
    public let subelements: [Subelement]

    public var apReachability: UInt8 { UInt8(bssidInfo & 0b11) }
    public var sameSecurity: Bool { bssidInfo & (1 << 2) != 0 }
    public var sameKeyScope: Bool { bssidInfo & (1 << 3) != 0 }
    public var spectrumManagement: Bool { bssidInfo & (1 << 4) != 0 }
    public var qos: Bool { bssidInfo & (1 << 5) != 0 }
    public var apsd: Bool { bssidInfo & (1 << 6) != 0 }
    public var radioMeasurement: Bool { bssidInfo & (1 << 7) != 0 }
    public var mobilityDomain: Bool { bssidInfo & (1 << 10) != 0 }
    public var highThroughput: Bool { bssidInfo & (1 << 11) != 0 }
    public var veryHighThroughput: Bool { bssidInfo & (1 << 12) != 0 }
    public var ftm: Bool { bssidInfo & (1 << 13) != 0 }
    public var he: Bool { bssidInfo & (1 << 14) != 0 }
    public var eht: Bool { bssidInfo & (1 << 21) != 0 }

    public var reachabilityLabel: String {
        switch apReachability {
        case 1: return "not reachable"
        case 2: return "unknown"
        case 3: return "reachable"
        default: return "reserved"
        }
    }

    public var phyLabel: String {
        switch phyType {
        case 0: return "unspecified"
        case 1: return "FHSS"
        case 2: return "DSSS"
        case 3: return "IR"
        case 4: return "OFDM"
        case 5: return "HR/DSSS"
        case 6: return "ERP"
        case 7: return "HT"
        case 8: return "DMG"
        case 9: return "VHT"
        case 10: return "TVHT"
        case 11: return "S1G"
        case 12: return "CDMG"
        case 13: return "CMMG"
        case 14: return "HE"
        default: return "type \(phyType)"
        }
    }

    public var summary: String {
        "\(bssid) · \(reachabilityLabel) · class \(operatingClass) channel \(channelNumber) · \(phyLabel)"
    }

    public var detailLines: [String] {
        var lines = [
            "BSSID: \(bssid)",
            "AP Reachability: \(reachabilityLabel)",
            "BSSID Information: 0x\(String(format: "%08X", bssidInfo))",
            "Operating Class: \(operatingClass)",
            "Channel Number: \(channelNumber)",
            "PHY Type: \(phyLabel)",
        ]
        var capabilities: [String] = []
        if sameSecurity { capabilities.append("same security") }
        if sameKeyScope { capabilities.append("same key scope") }
        if spectrumManagement { capabilities.append("spectrum management") }
        if qos { capabilities.append("QoS") }
        if apsd { capabilities.append("APSD") }
        if radioMeasurement { capabilities.append("radio measurement") }
        if mobilityDomain { capabilities.append("mobility domain") }
        if highThroughput { capabilities.append("HT") }
        if veryHighThroughput { capabilities.append("VHT") }
        if ftm { capabilities.append("FTM") }
        if he { capabilities.append("HE") }
        if eht { capabilities.append("EHT") }
        if !capabilities.isEmpty {
            lines.append("Capabilities: \(capabilities.joined(separator: ", "))")
        }
        for subelement in subelements {
            switch subelement.id {
            case 3:
                if let preference = subelement.data.first {
                    lines.append("Candidate Preference: \(preference)")
                } else {
                    lines.append("Candidate Preference: empty")
                }
            case 1:
                if subelement.data.count >= 4 {
                    let offset = UInt16(subelement.data[0]) | UInt16(subelement.data[1]) << 8
                    let interval = UInt16(subelement.data[2]) | UInt16(subelement.data[3]) << 8
                    lines.append("TSF Information: offset \(offset), beacon interval \(interval)")
                } else {
                    lines.append("TSF Information: \(subelement.data.count) bytes")
                }
            default:
                lines.append("Subelement \(subelement.id): \(subelement.data.count) bytes")
            }
        }
        return lines
    }

    /// Parses the 13-byte fixed body plus optional subelements. Returns nil
    /// when the body is shorter than 13 bytes.
    public static func parseBody(_ data: Data) -> NeighborReport? {
        let bytes = Array(data)
        guard bytes.count >= 13 else { return nil }
        let bssid = bytes[0..<6].map { String(format: "%02x", $0) }.joined(separator: ":")
        let info =
            UInt32(bytes[6]) | UInt32(bytes[7]) << 8 | UInt32(bytes[8]) << 16
            | UInt32(bytes[9]) << 24
        var subelements: [Subelement] = []
        var index = 13
        while index + 2 <= bytes.count {
            let id = bytes[index]
            let length = Int(bytes[index + 1])
            index += 2
            guard index + length <= bytes.count else { break }
            subelements.append(Subelement(id: id, data: Array(bytes[index..<(index + length)])))
            index += length
        }
        return NeighborReport(
            bssid: bssid, bssidInfo: info, operatingClass: bytes[10], channelNumber: bytes[11],
            phyType: bytes[12], subelements: subelements)
    }
}

public enum NeighborReportParser {
    /// Parses concatenated Neighbor Report elements (ID 52). Stops at the first
    /// non-52 element or truncated element and reports the leftover byte count.
    public static func parseElements(_ data: Data) -> (reports: [NeighborReport], leftover: Int) {
        let bytes = Array(data)
        var reports: [NeighborReport] = []
        var index = 0
        while index + 2 <= bytes.count {
            let id = bytes[index]
            let length = Int(bytes[index + 1])
            guard id == 52 else { break }
            guard index + 2 + length <= bytes.count else { break }
            let body = Data(bytes[(index + 2)..<(index + 2 + length)])
            if let report = NeighborReport.parseBody(body) {
                reports.append(report)
            }
            index += 2 + length
        }
        return (reports, bytes.count - index)
    }
}
