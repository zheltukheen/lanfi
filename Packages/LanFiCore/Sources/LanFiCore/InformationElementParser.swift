import Foundation

/// Decodes 802.11 information elements from the raw beacon/probe-response
/// payload exposed by CoreWLAN. Kept free of CoreWLAN and UI dependencies so it
/// can be unit tested and reused.
public struct InformationElementParser {

    public struct ParsedIEInfo: Sendable {
        public let elements: [InformationElement]
        public let ieCount: Int?
        public let channelUtilization: Int?
        public let stations: Int?
        public let clients: Int?
        public let streams: Int?
        public let fastTransition: Bool?
        public let pmfRequired: Bool?
        public let pmfCapable: Bool?
        public let wpsEnabled: Bool?
        public let wpsSummary: String?
        public let wpsState: String?
        public let wpsLocked: Bool?
        public let wpsSelectedRegistrar: Bool?
        public let wpsConfigMethods: [String]?
        public let wpsVersion2: UInt8?
        public let protectionMode: String?
        public let saeH2E: Bool?
        public let saePK: Bool?
        public let ftOverDS: Bool?
        public let neighborReport: Bool?
        public let bssTransition: Bool?
        /// The element whose declared length ran past the frame body, if any.
        /// The chain after it cannot be trusted, so the walk stops there.
        public let truncatedElementId: Int?
        /// Bytes left over that cannot hold a two-octet element header.
        public let trailingByteCount: Int

        public static let empty = ParsedIEInfo(
            elements: [],
            ieCount: nil,
            channelUtilization: nil,
            stations: nil,
            clients: nil,
            streams: nil,
            fastTransition: nil,
            pmfRequired: nil,
            pmfCapable: nil,
            wpsEnabled: nil,
            wpsSummary: nil,
            wpsState: nil,
            wpsLocked: nil,
            wpsSelectedRegistrar: nil,
            wpsConfigMethods: nil,
            wpsVersion2: nil,
            protectionMode: nil,
            saeH2E: nil,
            saePK: nil,
            ftOverDS: nil,
            neighborReport: nil,
            bssTransition: nil,
            truncatedElementId: nil,
            trailingByteCount: 0
        )
    }

    public static func parse(_ data: Data?) -> ParsedIEInfo {
        guard let data, !data.isEmpty else { return .empty }

        var elements: [InformationElement] = []
        var index = 0
        var sequence = 0

        var supportedRates: [RateEntry] = []
        var supportedRatesLength = 0
        var supportedRatesInsertIndex: Int? = nil
        var supportedRatesId: Int? = nil

        var stations: Int? = nil
        var clients: Int? = nil
        var channelUtilization: Int? = nil
        var fastTransition: Bool? = nil
        var pmfRequired: Bool? = nil
        var pmfCapable: Bool? = nil
        var wpsEnabled: Bool? = nil
        var wpsSummary: String? = nil
        var wpsState: String? = nil
        var wpsLocked: Bool? = nil
        var wpsSelectedRegistrar: Bool? = nil
        var wpsConfigMethods: [String]? = nil
        var wpsVersion2: UInt8? = nil
        var protectionMode: String? = nil
        var saeH2E: Bool? = nil
        var saePK: Bool? = nil
        var ftOverDS: Bool? = nil
        var neighborReport: Bool? = nil
        var bssTransition: Bool? = nil
        var htStreams: Int? = nil
        var vhtStreams: Int? = nil
        var heStreams: Int? = nil
        var truncatedElementId: Int? = nil
        var trailingByteCount = 0

        while index + 2 <= data.count {
            let elementId = Int(data[index])
            let length = Int(data[index + 1])
            index += 2
            guard index + length <= data.count else {
                // A declared length that overruns the frame is a real defect:
                // the remaining chain is lost, so the caller must know.
                truncatedElementId = elementId
                break
            }

            let payload = data.subdata(in: index..<(index + length))
            index += length

            switch elementId {
            case 1, 50:
                if supportedRatesInsertIndex == nil { supportedRatesInsertIndex = elements.count }
                supportedRatesLength += length
                if elementId == 1 { supportedRatesId = 1 }
                if elementId == 50, supportedRatesId == nil { supportedRatesId = 50 }
                supportedRates.append(contentsOf: decodeSupportedRates(payload))
                continue
            case 11:
                let parsed = parseBssLoad(payload)
                stations = parsed.stationCount ?? stations
                clients = parsed.stationCount ?? clients
                channelUtilization = parsed.channelUtilization ?? channelUtilization
            case 45:
                htStreams = max(htStreams ?? 0, parseHtStreams(payload))
            case 61:
                protectionMode = parseHtProtection(payload) ?? protectionMode
            case 48:
                if let rsn = parseRsn(payload) {
                    fastTransition = rsn.fastTransition
                    pmfRequired = rsn.pmfRequired
                    pmfCapable = rsn.pmfCapable
                }
            case 54:
                if payload.count >= 3 {
                    ftOverDS = (payload[payload.startIndex + 2] & 0x01) != 0
                }
            case 70:
                if let first = payload.first {
                    neighborReport = (first & 0x02) != 0
                }
            case 127:
                if payload.count >= 3 {
                    bssTransition = (payload[payload.startIndex + 2] & 0x08) != 0
                }
            case 244:
                let rsnxe = rsnxeCapabilities(payload)
                saeH2E = rsnxe.h2e
                saePK = rsnxe.pk
            case 221:
                // Wi-Fi Alliance WPS vendor IE: 00:50:F2 type 4.
                if payload.count >= 4,
                    payload[payload.startIndex] == 0x00,
                    payload[payload.startIndex + 1] == 0x50,
                    payload[payload.startIndex + 2] == 0xF2,
                    payload[payload.startIndex + 3] == 0x04
                {
                    let wps = decodeWpsAttributes(Data(payload.dropFirst(4)))
                    wpsEnabled = true
                    wpsSummary = wps.summary
                    wpsState = wps.state
                    wpsLocked = wps.locked
                    wpsSelectedRegistrar = wps.selectedRegistrar
                    wpsConfigMethods = wps.configMethods
                    wpsVersion2 = wps.version2
                }
            case 191:
                vhtStreams = max(vhtStreams ?? 0, parseVhtStreams(payload))
            case 255:
                heStreams = max(heStreams ?? 0, parseHeStreams(payload))
            default:
                break
            }

            let element = buildInformationElement(
                elementId: elementId,
                length: length,
                payload: payload
            )
            sequence += 1
            let withId = InformationElement(
                id: "\(elementId)-\(sequence)",
                elementId: elementId,
                length: length,
                name: element.name,
                summary: element.summary,
                detailLines: element.detailLines,
                rawHex: element.rawHex
            )
            elements.append(withId)
        }

        if truncatedElementId == nil, index < data.count {
            trailingByteCount = data.count - index
        }

        if !supportedRates.isEmpty {
            let summary = formatSupportedRates(supportedRates)
            let rawHex = "-"
            let detailLines = supportedRateDetailLines(supportedRates)
            let supported = InformationElement(
                id: "1-0",
                elementId: supportedRatesId ?? 1,
                length: supportedRatesLength,
                name: "Supported Rates",
                summary: summary,
                detailLines: detailLines,
                rawHex: rawHex
            )
            if let insertIndex = supportedRatesInsertIndex, insertIndex <= elements.count {
                elements.insert(supported, at: insertIndex)
            } else {
                elements.append(supported)
            }
        }

        let streamCandidates = [htStreams, vhtStreams, heStreams].compactMap { $0 }
        let streams = streamCandidates.max()

        return ParsedIEInfo(
            elements: elements,
            ieCount: elements.isEmpty ? nil : elements.count,
            channelUtilization: channelUtilization,
            stations: stations,
            clients: clients,
            streams: streams == 0 ? nil : streams,
            fastTransition: fastTransition,
            pmfRequired: pmfRequired,
            pmfCapable: pmfCapable,
            wpsEnabled: wpsEnabled,
            wpsSummary: wpsSummary,
            wpsState: wpsState,
            wpsLocked: wpsLocked,
            wpsSelectedRegistrar: wpsSelectedRegistrar,
            wpsConfigMethods: wpsConfigMethods,
            wpsVersion2: wpsVersion2,
            protectionMode: protectionMode,
            saeH2E: saeH2E,
            saePK: saePK,
            ftOverDS: ftOverDS,
            neighborReport: neighborReport,
            bssTransition: bssTransition,
            truncatedElementId: truncatedElementId,
            trailingByteCount: trailingByteCount
        )
    }

    private struct ElementDetails {
        let name: String
        let summary: String
        let detailLines: [String]
        let rawHex: String
    }

    /// One dispatcher over five groups. It was a single 176-line switch that
    /// mixed SSID identity, radio capabilities, security and vendor blocks, so
    /// adding a capability meant scrolling past everything else.
    private static func buildInformationElement(
        elementId: Int, length: Int, payload: Data
    ) -> ElementDetails {
        let rawHex = hexString(payload)
        if let details =
            identityDetails(elementId, payload, rawHex)
            ?? radioDetails(elementId, payload, rawHex)
            ?? securityDetails(elementId, payload, rawHex)
            ?? neighborDetails(elementId, payload, rawHex)
            ?? vendorDetails(elementId, payload, rawHex)
        {
            return details
        }
        return raw(defaultElementName(for: elementId), rawHex)
    }

    private static func raw(_ name: String, _ rawHex: String) -> ElementDetails {
        ElementDetails(
            name: name, summary: "Raw: \(rawHex)", detailLines: ["Raw: \(rawHex)"], rawHex: rawHex)
    }

    // MARK: - Element groups

    /// SSID, channel, DTIM, country and the two power elements.
    private static func identityDetails(
        _ elementId: Int, _ payload: Data, _ rawHex: String
    ) -> ElementDetails? {
        switch elementId {
        case 0:
            let ssid = decodeSSID(payload)
            return ElementDetails(
                name: "SSID",
                summary: ssid.isEmpty ? "<Hidden>" : ssid,
                detailLines: [
                    "SSID: \(ssid.isEmpty ? "<Hidden>" : ssid)",
                    "SSID Data: \(rawHex)",
                ],
                rawHex: rawHex
            )
        case 3:
            let channel = payload.first.map { Int($0) } ?? 0
            let summary = "Current channel: \(channel)"
            return ElementDetails(
                name: "DSSS Parameter Set",
                summary: summary,
                detailLines: ["Current channel: \(channel)"],
                rawHex: rawHex
            )
        case 5:
            let dtimCount = payload.count > 0 ? payload[0] : 0
            let dtimPeriod = payload.count > 1 ? payload[1] : 0
            let summary = "DTIM Count: \(dtimCount), DTIM Period: \(dtimPeriod)"
            return ElementDetails(
                name: "Traffic Indication Map",
                summary: summary,
                detailLines: [
                    "DTIM Count: \(dtimCount)",
                    "DTIM Period: \(dtimPeriod)",
                ],
                rawHex: rawHex
            )
        case 7:
            let countryInfo = decodeCountryDetails(payload)
            return ElementDetails(
                name: "Country", summary: countryInfo.summary, detailLines: countryInfo.detailLines,
                rawHex: rawHex)
        case 32:
            let value = payload.first.map { Int($0) } ?? 0
            let summary = "\(value) dB"
            return ElementDetails(
                name: "Power Constraint",
                summary: summary,
                detailLines: ["Power Constraint: \(summary)"],
                rawHex: rawHex
            )
        case 35:
            let tx = payload.count > 0 ? payload[0] : 0
            let margin = payload.count > 1 ? payload[1] : 0
            let summary = "Transmit Power: \(tx) dBm"
            return ElementDetails(
                name: "TPC Report",
                summary: summary,
                detailLines: [
                    "Transmit Power: \(tx) dBm",
                    "Link Margin: \(margin) dB",
                ],
                rawHex: rawHex
            )
        default:
            return nil
        }
    }

    /// HT/VHT/HE capability and operation elements, the extended capabilities
    /// element, BSS load and the multiple-BSSID element.
    private static func radioDetails(
        _ elementId: Int, _ payload: Data, _ rawHex: String
    ) -> ElementDetails? {
        switch elementId {
        case 11:
            let load = decodeBssLoad(payload)
            return ElementDetails(
                name: "BSS Load", summary: load.summary, detailLines: load.detailLines,
                rawHex: rawHex)
        case 71:
            let mbssid = decodeMultipleBssid(payload)
            return ElementDetails(
                name: "Multiple BSSID",
                summary: mbssid.summary,
                detailLines: mbssid.detailLines,
                rawHex: rawHex
            )
        case 70:
            let summary = decodeRmCapabilities(payload)
            return ElementDetails(
                name: "RM Enabled Capabilities",
                summary: summary,
                detailLines: ["RM Enabled Capabilities: \(summary)"],
                rawHex: rawHex
            )
        case 45:
            let summary = decodeHtCapabilities(payload)
            return ElementDetails(
                name: "HT Capabilities",
                summary: summary,
                detailLines: ["HT Capabilities: \(summary)"],
                rawHex: rawHex
            )
        case 61:
            let summary = decodeHtOperation(payload)
            return ElementDetails(
                name: "HT Operation",
                summary: summary,
                detailLines: ["HT Operation: \(summary)"],
                rawHex: rawHex
            )
        case 127:
            let summary = decodeExtendedCapabilities(payload)
            return ElementDetails(
                name: "Extended Capabilities",
                summary: summary,
                detailLines: ["Extended Capabilities: \(summary)"],
                rawHex: rawHex
            )
        case 193:
            let extendedLoad = decodeExtendedBssLoad(payload)
            return ElementDetails(
                name: "Extended BSS Load",
                summary: extendedLoad.summary,
                detailLines: extendedLoad.detailLines,
                rawHex: rawHex
            )
        case 191:
            let summary = decodeVhtCapabilities(payload)
            return ElementDetails(
                name: "VHT Capabilities",
                summary: summary,
                detailLines: ["VHT Capabilities: \(summary)"],
                rawHex: rawHex
            )
        case 192:
            let summary = decodeVhtOperation(payload)
            return ElementDetails(
                name: "VHT Operation",
                summary: summary,
                detailLines: ["VHT Operation: \(summary)"],
                rawHex: rawHex
            )
        case 195:
            let summary = "Local EIRP"
            return ElementDetails(
                name: "Transmit Power Envelope",
                summary: summary,
                detailLines: ["Transmit Power Envelope: \(summary)"],
                rawHex: rawHex
            )
        default:
            return nil
        }
    }

    private static func securityDetails(
        _ elementId: Int, _ payload: Data, _ rawHex: String
    ) -> ElementDetails? {
        if elementId == 244 {
            let rsnxe = rsnxeCapabilities(payload)
            return ElementDetails(
                name: "RSNXE", summary: rsnxe.summary, detailLines: rsnxe.lines, rawHex: rawHex)
        }
        guard elementId == 48 else { return nil }
        guard let rsn = parseRsn(payload) else { return raw("RSNE", rawHex) }
        var lines: [String] = []
        lines.append("Group Cipher: \(rsn.groupCipher)")
        lines.append(
            "Pairwise Cipher(s): \(rsn.pairwise.isEmpty ? "-" : rsn.pairwise.joined(separator: ", "))")
        lines.append("AKM Suite(s): \(rsn.akms.isEmpty ? "-" : rsn.akms.joined(separator: ", "))")
        if !rsn.capabilities.isEmpty {
            lines.append("RSN Capabilities: \(rsn.capabilities.joined(separator: ", "))")
        }
        if let gmcs = rsn.groupManagementCipher {
            lines.append("Group Management Cipher: \(gmcs)")
        }
        return ElementDetails(
            name: "RSNE",
            summary: rsn.summary,
            detailLines: lines,
            rawHex: rawHex
        )
    }

    private static func neighborDetails(
        _ elementId: Int, _ payload: Data, _ rawHex: String
    ) -> ElementDetails? {
        if elementId == 52 {
            guard let report = NeighborReport.parseBody(payload) else {
                return raw("Neighbor Report", rawHex)
            }
            return ElementDetails(
                name: "Neighbor Report", summary: report.summary,
                detailLines: report.detailLines, rawHex: rawHex)
        }
        if elementId == 54 {
            guard payload.count >= 3 else { return raw("Mobility Domain", rawHex) }
            let mdid = UInt16(payload[payload.startIndex]) << 8 | UInt16(payload[payload.startIndex + 1])
            let overDS = (payload[payload.startIndex + 2] & 0x01) != 0
            let summary = String(format: "MDID 0x%04X", mdid) + (overDS ? " · FT over DS" : "")
            return ElementDetails(
                name: "Mobility Domain", summary: summary,
                detailLines: ["MDID: \(String(format: "0x%04X", mdid))", "FT over DS: \(overDS ? "yes" : "no")"],
                rawHex: rawHex)
        }
        guard elementId == 201 else { return nil }
        let neighbors = ReducedNeighborReport.parse(payload)
        let sixGHz = neighbors.filter(\.isSixGHz)
        let summary =
            neighbors.isEmpty
            ? "Reduced Neighbor Report"
            : "\(neighbors.count) neighbour\(neighbors.count == 1 ? "" : "s")"
                + (sixGHz.isEmpty ? "" : " · \(sixGHz.count) on 6 GHz")
        var lines = neighbors.map { "\($0.bandLabel) · \($0.summary)" }
        if lines.isEmpty { lines = ["Raw: \(rawHex)"] }
        return ElementDetails(
            name: "Reduced Neighbor Report", summary: summary, detailLines: lines, rawHex: rawHex)
    }

    /// Vendor-specific and the extension-element container, which decode into
    /// their own (name, summary, lines) triples.
    private static func vendorDetails(
        _ elementId: Int, _ payload: Data, _ rawHex: String
    ) -> ElementDetails? {
        switch elementId {
        case 221:
            let vendor = decodeVendorSpecific(payload)
            return ElementDetails(
                name: vendor.name, summary: vendor.summary, detailLines: vendor.detailLines,
                rawHex: rawHex)
        case 255:
            let ext = decodeExtensionElement(payload)
            return ElementDetails(
                name: ext.name, summary: ext.summary, detailLines: ext.detailLines, rawHex: rawHex)
        default:
            return nil
        }
    }

    private static func decodeSSID(_ data: Data) -> String {
        if let ssid = String(data: data, encoding: .utf8) {
            return ssid.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return ""
    }

    private struct RateEntry {
        let value: Double
        let isBasic: Bool
    }

    private static func decodeSupportedRates(_ data: Data) -> [RateEntry] {
        data.map { byte in
            RateEntry(
                value: Double(byte & 0x7F) * 0.5,
                isBasic: (byte & 0x80) != 0
            )
        }
    }

    private static func formatSupportedRates(_ rates: [RateEntry]) -> String {
        guard !rates.isEmpty else { return "-" }
        let formatted = rates.map { entry -> String in
            let rate = entry.value
            if rate.truncatingRemainder(dividingBy: 1) == 0 {
                return entry.isBasic ? "\(Int(rate))(B)" : "\(Int(rate))"
            }
            let value = String(format: "%.1f", rate)
            return entry.isBasic ? "\(value)(B)" : value
        }
        return "\(formatted.joined(separator: ", ")) Mbps"
    }

    private static func supportedRateDetailLines(_ rates: [RateEntry]) -> [String] {
        rates.map { entry in
            let rate = entry.value
            let rateText: String
            if rate.truncatingRemainder(dividingBy: 1) == 0 {
                rateText = "\(Int(rate))"
            } else {
                rateText = String(format: "%.1f", rate)
            }
            let modulation = rate <= 11 ? "DSSS" : "OFDM"
            var value = "\(rateText) Mbps (\(modulation))"
            if entry.isBasic { value += " (BSS Basic Rate)" }
            return "Supported Rate: \(value)"
        }
    }

    private static func decodeCountryDetails(_ data: Data) -> (summary: String, detailLines: [String]) {
        guard data.count >= 3 else { return (summary: "-", detailLines: ["Country Code: -"]) }
        let code = String(bytes: data.prefix(2), encoding: .ascii) ?? "-"
        let envChar = data[2]
        let envLabel: String
        switch envChar {
        case 0x20: envLabel = "All"
        case 0x49: envLabel = "Indoor"
        case 0x4F: envLabel = "Outdoor"
        default: envLabel = String(UnicodeScalar(envChar))
        }
        let summary = "\(code) (\(envLabel))"
        var lines: [String] = [
            "Country Code: \(code)",
            "Environment: \(envLabel)",
        ]
        if data.count > 3 {
            var index = 3
            while index + 2 < data.count {
                let first = Int(data[index])
                let count = Int(data[index + 1])
                let power = Int(data[index + 2])
                let last = max(first, first + count - 1)
                lines.append("Country Info: Channels \(first) to \(last): \(power) dBm")
                index += 3
            }
        }
        return (summary: summary, detailLines: lines)
    }

    private static func decodeRmCapabilities(_ data: Data) -> String {
        guard !data.isEmpty else { return "Raw: \(hexString(data))" }
        let names: [(Int, Int, String)] = [
            (0, 0, "Link Measurement"),
            (0, 1, "Neighbor Report"),
            (0, 2, "Beacon Passive Measurement"),
            (0, 3, "Beacon Active Measurement"),
            (0, 4, "Beacon Table Measurement"),
            (0, 5, "LCI Measurement"),
            (0, 6, "Location Civic Measurement"),
            (0, 7, "FTM Range Reporting"),
        ]
        var features: [String] = []
        for (byteIndex, bit, name) in names {
            if byteIndex < data.count, (data[byteIndex] & (1 << bit)) != 0 {
                features.append(name)
            }
        }
        if features.isEmpty { return "Raw: \(hexString(data))" }
        let list =
            features.count > 9 ? features.prefix(9).joined(separator: ", ") + ", …" : features.joined(separator: ", ")
        return list
    }

    private static func decodeHtCapabilities(_ data: Data) -> String {
        guard data.count >= 4 else { return "Raw: \(hexString(data))" }
        let cap = UInt16(data[0]) | (UInt16(data[1]) << 8)
        let supports40 = (cap & (1 << 1)) != 0
        let shortGi20 = (cap & (1 << 5)) != 0
        let shortGi40 = (cap & (1 << 6)) != 0
        var parts: [String] = [supports40 ? "20/40 MHz" : "20 MHz"]
        if shortGi20 { parts.append("Short GI for 20 MHz") }
        if shortGi40 { parts.append("Short GI for 40 MHz") }
        let streams = parseHtStreams(data)
        if streams > 0 { parts.append("\(streams) Spatial Streams") }
        return parts.joined(separator: ", ")
    }

    private static func parseHtStreams(_ data: Data) -> Int {
        guard data.count >= 16 else { return 0 }
        let mcsBytes = data[3..<11]
        var count = 0
        for byte in mcsBytes.prefix(4) where byte != 0 {
            count += 1
        }
        return count
    }

    private static func decodeHtOperation(_ data: Data) -> String {
        guard data.count >= 3 else { return "Raw: \(hexString(data))" }
        let primaryChannel = data[0]
        let htInfo = data[1]
        let secondaryOffset = htInfo & 0x3
        let secondaryLabel: String
        switch secondaryOffset {
        case 1: secondaryLabel = "+1"
        case 3: secondaryLabel = "-1"
        default: secondaryLabel = "0"
        }
        let widthSupported = (htInfo & 0x4) != 0
        let protection = parseHtProtection(data) ?? "Unknown"
        return
            "Primary Channel: \(primaryChannel) (\(widthSupported ? "Any Width Supported" : "20 MHz Only")), Secondary Channel Offset: \(secondaryLabel), \(protection)"
    }

    private static func parseHtProtection(_ data: Data) -> String? {
        guard data.count >= 3 else { return nil }
        let htProtection = data[2] & 0x3
        switch htProtection {
        case 0: return "No protection mode"
        case 1: return "Non-member protection mode"
        case 2: return "20 MHz protection mode"
        case 3: return "Mixed mode"
        default: return nil
        }
    }

    private static func decodeExtendedCapabilities(_ data: Data) -> String {
        guard data.count >= 3 else { return "Raw: \(hexString(data))" }
        let features: [(Int, Int, String)] = [
            (2, 0, "Extended Channel Switching"),
            (2, 3, "BSS Transition"),
            (2, 4, "TFS"),
            (2, 5, "WNM Sleep Mode"),
            (2, 6, "TIM Broadcast"),
            (3, 1, "SSID List"),
            (3, 6, "Operating Mode Notification"),
            (4, 2, "TWT Responder"),
        ]
        var parts: [String] = []
        for (byteIndex, bit, name) in features {
            if byteIndex < data.count, (data[byteIndex] & (1 << bit)) != 0 {
                parts.append(name)
            }
        }
        if data.count >= 11, (data[10] & 0x10) != 0 {
            parts.append("Beacon Protection")
        }
        return parts.isEmpty ? "Raw: \(hexString(data))" : parts.joined(separator: ", ")
    }

    private static func decodeVhtCapabilities(_ data: Data) -> String {
        guard data.count >= 12 else { return "Raw: \(hexString(data))" }
        let capInfo = UInt32(data[0]) | (UInt32(data[1]) << 8) | (UInt32(data[2]) << 16) | (UInt32(data[3]) << 24)
        let shortGi80 = (capInfo & (1 << 5)) != 0
        let shortGi160 = (capInfo & (1 << 6)) != 0
        var parts: [String] = []
        if shortGi80 { parts.append("Short GI for 80 MHz") }
        if shortGi160 { parts.append("Short GI for 160 MHz") }
        let streams = parseVhtStreams(data)
        if streams > 0 { parts.append("\(streams) Spatial Streams") }
        return parts.isEmpty ? "Raw: \(hexString(data))" : parts.joined(separator: ", ")
    }

    private static func parseVhtStreams(_ data: Data) -> Int {
        guard data.count >= 6 else { return 0 }
        let rxMap = UInt16(data[4]) | (UInt16(data[5]) << 8)
        var streams = 0
        for i in 0..<8 {
            let value = (rxMap >> (i * 2)) & 0x3
            if value != 3 { streams += 1 }
        }
        return streams
    }

    private static func decodeVhtOperation(_ data: Data) -> String {
        guard data.count >= 3 else { return "Raw: \(hexString(data))" }
        let channelWidth = data[0]
        let widthLabel: String
        switch channelWidth {
        case 0: widthLabel = "20/40 MHz"
        case 1: widthLabel = "80 MHz"
        case 2: widthLabel = "160 MHz or 80+80 MHz"
        default: widthLabel = "Unknown"
        }
        let seg0 = data[1]
        let seg1 = data[2]
        return
            "Channel Width: \(widthLabel), Channel Center Frequency Segment 0: \(seg0), Channel Center Frequency Segment 1: \(seg1)"
    }

    private static func decodeExtensionElement(_ data: Data) -> (name: String, summary: String, detailLines: [String]) {
        guard let extId = data.first else {
            return (name: "Extension", summary: "Raw: \(hexString(data))", detailLines: ["Raw: \(hexString(data))"])
        }
        let payload = data.dropFirst()
        switch extId {
        case 35:
            let info = decodeHeCapabilities(Data(payload))
            return (name: "Extension: HE Capabilities", summary: info.summary, detailLines: info.detailLines)
        case 36:
            let info = decodeHeOperation(Data(payload))
            return (name: "Extension: HE Operation", summary: info.summary, detailLines: info.detailLines)
        case 39:
            // 802.11ax: the Spatial Reuse Parameter Set is extension 39.
            let summary = decodeSpatialReuse(Data(payload))
            return (name: "Extension: Spatial Reuse Parameter Set", summary: summary, detailLines: [summary])
        case 42:
            let change = decodeBssColorChange(Data(payload))
            return (
                name: "Extension: BSS Color Change Announcement", summary: change.summary,
                detailLines: change.detailLines
            )
        case 55:
            // Extension 55 is the Multiple BSSID Configuration element; the
            // Spatial Reuse Parameter Set is 39. Reading 55 as spatial reuse
            // named the wrong element for every 6 GHz beacon.
            let summary = "Multiple BSSID Configuration (\(payload.count) bytes)"
            return (
                name: "Extension: Multiple BSSID Configuration", summary: summary,
                detailLines: ["Multiple BSSID Configuration: \(hexString(Data(payload)))"]
            )
        case 12:
            let summary = "Wireless Multimedia (WMM)"
            return (
                name: "Extension: MU EDCA Parameter Set", summary: summary,
                detailLines: ["MU EDCA Parameter Set: \(summary)"]
            )
        case 106:
            return decodeEhtOperation(Data(payload))
        case 107:
            return decodeMultiLink(Data(payload))
        case 108:
            return (
                name: "Extension: EHT Capabilities",
                summary: "EHT Capabilities (\(payload.count) bytes)",
                detailLines: ["EHT Capabilities: \(hexString(Data(payload)))"]
            )
        case 151, 152, 153, 154, 155, 156, 157, 158, 159:
            return decodeUHR(extId: extId, payload: Data(payload))
        default:
            return (name: "Extension", summary: "Raw: \(hexString(data))", detailLines: ["Raw: \(hexString(data))"])
        }
    }

    /// 802.11bn D2.0 UHR elements, extension IDs 151–159 (UHR Operation and
    /// Capabilities, MAPC, SMD, BSS SMD transition parameters, Channel Usage,
    /// mode change, parameter update and TXPI). D2.0 is still a draft, so the
    /// decoder spells out only the fields whose order is documented and always
    /// keeps the raw bytes; nothing is invented for a subfield it cannot read.
    private static func decodeUHR(
        extId: UInt8, payload: Data
    ) -> (name: String, summary: String, detailLines: [String]) {
        let raw = hexString(payload)
        let draft = "D2.0 draft"
        switch extId {
        case 151:
            return (
                name: "Extension: UHR Operation",
                summary: "UHR Operation · \(draft) (\(payload.count) bytes)",
                detailLines: [
                    "UHR Operation parameters carried in this element: \(payload.count) bytes",
                    "D2.0 places NPCA, DBE and DSO operation parameters here; LanFi keeps the raw bytes instead of guessing their order.",
                    "Raw: \(raw)",
                ]
            )
        case 152:
            var details = ["UHR Capabilities · \(draft), \(payload.count) bytes"]
            var supported: [String] = []
            if payload.count >= 2 {
                let start = payload.startIndex
                let low =
                    UInt16(payload[start]) | (UInt16(payload[start + 1]) << 8)
                let masks: [(name: String, mask: UInt16)] = [
                    ("NPCA", 1 << 3),
                    ("DSO", 1 << 7),
                    ("P-EDCA", 1 << 8),
                    ("DBE", 1 << 9),
                ]
                for (name, mask) in masks where low & mask != 0 { supported.append(name) }
                details.append(
                    "UHR MAC capability bits 0–15: 0x\(String(format: "%04X", low))")
                for (name, mask) in masks {
                    details.append("\(name): \(low & mask != 0 ? "supported" : "not supported")")
                }
            }
            if payload.count >= 5 {
                let byte = payload[payload.startIndex + 4]
                let features: [(name: String, mask: UInt8)] = [
                    ("Co-BF", 0x20), ("Co-SR", 0x40), ("MAPC enhanced measurement", 0x80),
                ]
                for (name, mask) in features {
                    let on = byte & mask != 0
                    if on { supported.append(name) }
                    details.append("\(name): \(on ? "supported" : "not supported")")
                }
            }
            details.append(
                "Field order follows 802.11bn D2.0; the raw bytes stay authoritative while the draft moves."
            )
            details.append("Raw: \(raw)")
            let suffix = supported.isEmpty ? "" : " · " + supported.joined(separator: ", ")
            return (
                name: "Extension: UHR Capabilities",
                summary: "UHR Capabilities · \(draft)\(suffix)",
                detailLines: details
            )
        case 153:
            var details = ["MAPC element · \(draft), \(payload.count) bytes"]
            if let control = payload.first {
                details.append(String(format: "MAPC control: 0x%02X", control))
                details.append("AP ID present: \(control & 0x01 != 0 ? "yes" : "no")")
            }
            if payload.count >= 4 {
                let start = payload.startIndex
                let capabilities = UInt16(payload[start + 2]) | (UInt16(payload[start + 3]) << 8)
                details.append(
                    "MAPC capabilities bitmap: 0x\(String(format: "%04X", capabilities))")
                details.append("MAPC common info length: \(payload[start + 1]) bytes")
            }
            details.append("Raw: \(raw)")
            return (
                name: "Extension: MAPC",
                summary: "MAPC · \(draft) (\(payload.count) bytes)",
                detailLines: details
            )
        case 154:
            return (
                name: "Extension: SMD",
                summary: "Seamless Mobility Domain · \(draft) (\(payload.count) bytes)",
                detailLines: ["SMD element · \(draft), \(payload.count) bytes", "Raw: \(raw)"]
            )
        case 155:
            return (
                name: "Extension: BSS SMD Transition Parameters",
                summary: "BSS SMD transition parameters · \(draft) (\(payload.count) bytes)",
                detailLines: [
                    "BSS SMD transition parameters · \(draft), \(payload.count) bytes",
                    "Raw: \(raw)",
                ]
            )
        case 156:
            return (
                name: "Extension: Channel Usage",
                summary: "Channel Usage · \(draft) (\(payload.count) bytes)",
                detailLines: ["Channel Usage · \(draft), \(payload.count) bytes", "Raw: \(raw)"]
            )
        case 157:
            return (
                name: "Extension: UHR Mode Change",
                summary: "UHR Mode Change · \(draft) (\(payload.count) bytes)",
                detailLines: ["UHR Mode Change · \(draft), \(payload.count) bytes", "Raw: \(raw)"]
            )
        case 158:
            return (
                name: "Extension: UHR Parameter Update",
                summary: "UHR Parameter Update · \(draft) (\(payload.count) bytes)",
                detailLines: ["UHR Parameter Update · \(draft), \(payload.count) bytes", "Raw: \(raw)"]
            )
        default:
            return (
                name: "Extension: TXPI",
                summary: "Transmit Power Information · \(draft) (\(payload.count) bytes)",
                detailLines: [
                    "Transmit Power Information · \(draft), \(payload.count) bytes",
                    "Raw: \(raw)",
                ]
            )
        }
    }

    private static func decodeMultiLink(_ data: Data) -> (name: String, summary: String, detailLines: [String]) {
        guard data.count >= 2 else {
            return (
                name: "Extension: Multi-Link",
                summary: "Multi-Link element (truncated)",
                detailLines: ["Multi-Link: \(hexString(data))"]
            )
        }
        let control = UInt16(data[data.startIndex]) | (UInt16(data[data.startIndex + 1]) << 8)
        let type = control & 0x07
        let typeName: String
        switch type {
        case 0: typeName = "Basic"
        case 1: typeName = "Probe request"
        case 2: typeName = "Reconfiguration"
        default: typeName = "type \(type)"
        }
        var details = [
            "Multi-Link control type: \(typeName)",
            "Multi-Link element length: \(data.count) bytes",
        ]
        var summary = "Multi-Link · \(typeName)"
        if type == 0, data.count >= 4 {
            let presence = UInt16(data[data.startIndex + 2]) | (UInt16(data[data.startIndex + 3]) << 8)
            var offset = 4
            if offset < data.count {
                let commonLength = Int(data[data.startIndex + offset])
                if commonLength > 0, offset + commonLength <= data.count {
                    let commonStart = offset + 1
                    if commonLength >= 7, commonStart + 6 <= data.count {
                        let mld = (0..<6).map { String(format: "%02X", data[data.startIndex + commonStart + $0]) }
                            .joined(separator: ":")
                        summary += " · AP MLD \(mld)"
                        details.append("AP MLD address: \(mld)")
                    }
                    details.append("Presence bitmap: 0x\(String(format: "%04X", presence))")
                    offset += commonLength
                    var links: [Int] = []
                    while offset + 2 <= data.count {
                        let subId = data[data.startIndex + offset]
                        let subLength = Int(data[data.startIndex + offset + 1])
                        offset += 2
                        guard offset + subLength <= data.count else { break }
                        if subId == 0, subLength >= 2 {
                            let staControl =
                                UInt16(data[data.startIndex + offset])
                                | (UInt16(data[data.startIndex + offset + 1]) << 8)
                            let linkID = Int(staControl & 0x000F)
                            links.append(linkID)
                            // STA Info starts with its own length octet; the MAC
                            // address (when advertised) follows it.
                            if staControl & 0x0020 != 0, subLength >= 9 {
                                let mac = (0..<6).map {
                                    String(format: "%02X", data[data.startIndex + offset + 3 + $0])
                                }.joined(separator: ":")
                                details.append("Link \(linkID) BSSID: \(mac)")
                            }
                        }
                        offset += subLength
                    }
                    if !links.isEmpty {
                        summary += " · links \(links.map(String.init).joined(separator: ","))"
                        details.append("Per-STA profile link IDs: \(links.map(String.init).joined(separator: ", "))")
                    }
                }
            }
        }
        return (name: "Extension: Multi-Link", summary: summary, detailLines: details)
    }

    private static func decodeEhtOperation(_ data: Data) -> (name: String, summary: String, detailLines: [String]) {
        guard data.count >= 2 else {
            return (
                name: "Extension: EHT Operation",
                summary: "EHT Operation (truncated)",
                detailLines: ["EHT Operation: \(hexString(data))"]
            )
        }
        let params = data[0]
        let infoPresent = params & 0x01 != 0
        let bitmapPresent = params & 0x02 != 0
        var details = [
            "EHT Operation parameters: 0x\(String(format: "%02X", params))"
        ]
        if params & 0x04 != 0 { details.append("Default PE duration: 16 µs") }
        if params & 0x40 != 0 { details.append("MCS 15: disabled") }

        var summary = "EHT Operation"
        var widthName = ""
        if infoPresent, data.count >= 8 {
            let widthCode = data[5] & 0x07
            let widths = [0: "20 MHz", 1: "40 MHz", 2: "80 MHz", 3: "160 MHz", 4: "320 MHz"]
            widthName = widths[Int(widthCode)] ?? "reserved"
            details.append("EHT Operation channel width \(widthName)")
            details.append("Channel center segment 0: \(data[6])")
            details.append("Channel center segment 1: \(data[7])")
            if bitmapPresent, data.count >= 10 {
                let bitmap = UInt16(data[8]) | (UInt16(data[9]) << 8)
                details.append("Disabled subchannel bitmap: 0x\(String(format: "%04X", bitmap))")
                let widthsPerCode = EHTPuncturing.subchannelsPerWidth
                let validCount =
                    widthsPerCode.indices.contains(Int(widthCode)) ? widthsPerCode[Int(widthCode)] : 0
                let punctured = (0..<validCount).filter { bitmap & (1 << $0) != 0 }.map { $0 + 1 }
                let puncturedText =
                    punctured.isEmpty ? "none" : punctured.map(String.init).joined(separator: ", ")
                details.append(
                    "Punctured subchannels: \(puncturedText) (of \(validCount))"
                )
                if !punctured.isEmpty {
                    summary += " · punctured \(punctured.map(String.init).joined(separator: ","))"
                }
            } else if bitmapPresent {
                details.append("Disabled subchannel bitmap: truncated")
            }
        }
        summary = widthName.isEmpty ? "\(summary) (no operation info)" : "\(summary) · \(widthName)"
        return (name: "Extension: EHT Operation", summary: summary, detailLines: details)
    }

    private static func decodeHeCapabilities(_ data: Data) -> (summary: String, detailLines: [String]) {
        guard !data.isEmpty else {
            return (summary: "HE Capabilities", detailLines: ["HE Capabilities"])
        }
        var details: [String] = []
        var offset = 0

        let macLen = min(6, data.count)
        let mac = data.prefix(macLen)
        offset += macLen
        details.append("HE MAC Capabilities: \(hexString(mac))")

        if offset < data.count {
            let phyLen = min(11, data.count - offset)
            let phy = data.subdata(in: offset..<(offset + phyLen))
            offset += phyLen
            details.append("HE PHY Capabilities: \(hexString(phy))")
        }

        var streams: Int? = nil
        if offset + 2 <= data.count {
            let heMcs = data.subdata(in: offset..<(offset + 2))
            streams = parseHeStreams(heMcs)
            details.append("HE MCS/NSS (80MHz RX): \(hexString(heMcs))")
        }

        var summaryParts: [String] = []
        if let streams, streams > 0 {
            summaryParts.append("\(streams) Spatial Streams")
        }
        let summary = summaryParts.isEmpty ? "HE Capabilities" : summaryParts.joined(separator: "; ")
        details.insert("HE Capabilities: \(summary)", at: 0)
        return (summary: summary, detailLines: details)
    }

    private static func decodeHeOperation(_ data: Data) -> (summary: String, detailLines: [String]) {
        guard data.count >= 1 else { return (summary: "HE Operation", detailLines: ["HE Operation"]) }
        // HE Operation Parameters is three octets; BSS Color Info follows it.
        let info = HEOperationInfo.parse(heOperationPayload: data)
        let color = info?.bssColor ?? (data.count >= 4 ? Int(data[3] & 0x3F) : 0)
        var summary = "BSS Color: \(color)"
        // Bit 6 is Partial BSS Color, bit 7 is BSS Color Disabled. Treating bit
        // 6 as "disabled" made every partial-colour AP look switched off.
        if info?.partialBSSColor == true { summary += " (Partial)" }
        if info?.bssColorDisabled == true { summary += " (Disabled)" }
        var details = [summary]
        if let info, info.twtRequired { details.append("TWT Required: yes") }
        if let sixGHz = SixGHzOperationInfo.parse(heOperationPayload: data) {
            summary += " · 6 GHz \(sixGHz.powerMode.shortLabel)"
            details.append(contentsOf: sixGHz.detailLines)
        }
        details.append("Raw: \(hexString(data))")
        return (summary: summary, detailLines: details)
    }

    private static func decodeSpatialReuse(_ data: Data) -> String {
        guard let first = data.first else { return "Spatial Reuse Parameters" }
        var parts: [String] = []
        if (first & 0x01) != 0 { parts.append("PSR Disallowed") }
        if (first & 0x02) != 0 { parts.append("Non-SRG OBSS PD SR Disallowed") }
        if (first & 0x04) != 0 { parts.append("Non-SRG OBSS PD Max Offset present") }
        if (first & 0x08) != 0 { parts.append("SRG Information present") }
        if (first & 0x10) != 0 { parts.append("HE-SIG-A SR 15 allowed") }
        return parts.isEmpty ? "Spatial Reuse Parameters" : parts.joined(separator: ", ")
    }

    /// BSS Color Change Announcement: switch countdown in TBTTs, then the new
    /// 6-bit colour. The countdown tells the client when the switch happens.
    private static func decodeBssColorChange(_ data: Data) -> (summary: String, detailLines: [String]) {
        guard data.count >= 2 else {
            return ("BSS Color Change Announcement (truncated)", ["BSS Color Change: \(hexString(data))"])
        }
        let countdown = Int(data[0])
        let color = Int(data[1] & 0x3F)
        let summary = "New color \(color) in \(countdown) TBTT\(countdown == 1 ? "" : "s")"
        return (
            summary,
            [
                "BSS Color Change: countdown \(countdown) TBTT\(countdown == 1 ? "" : "s")",
                "BSS Color Change: new color \(color)",
            ]
        )
    }

    private static func parseHeStreams(_ data: Data) -> Int {
        guard data.count >= 2 else { return 0 }
        let rxMap = UInt16(data[0]) | (UInt16(data[1]) << 8)
        var streams = 0
        for i in 0..<8 {
            let value = (rxMap >> (i * 2)) & 0x3
            if value != 3 { streams += 1 }
        }
        return streams
    }

    private static func decodeVendorSpecific(_ data: Data) -> (name: String, summary: String, detailLines: [String]) {
        guard data.count >= 3 else {
            return (
                name: "Vendor Specific", summary: "Raw: \(hexString(data))", detailLines: ["Raw: \(hexString(data))"]
            )
        }
        let oui = [data[0], data[1], data[2]]
        let ouiString = oui.map { String(format: "%02X", $0) }.joined()
        let vendor = OUIParser.vendor(for: ouiString)
        let vendorName: String
        if vendor == "-" || vendor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            vendorName = "Vendor Specific"
        } else if vendor.localizedCaseInsensitiveContains("Qualcomm") {
            vendorName = "Vendor Specific: Qualcomm"
        } else if vendor.localizedCaseInsensitiveContains("Microsoft") {
            vendorName = "Vendor Specific: Microsoft"
        } else if vendor.localizedCaseInsensitiveContains("TP-Link") {
            vendorName = "Vendor Specific: TP-Link"
        } else {
            vendorName = "Vendor Specific: \(vendor)"
        }

        if oui == [0x00, 0x50, 0xF2], data.count >= 4 {
            let type = data[3]
            if type == 2 {
                let wmm = decodeWmm(Data(data.dropFirst(4)))
                return (name: vendorName, summary: wmm.summary, detailLines: wmm.detailLines)
            }
            if type == 4 {
                let wps = decodeWpsAttributes(Data(data.dropFirst(4)))
                return (name: vendorName, summary: wps.summary, detailLines: wps.detailLines)
            }
        }

        // Wi-Fi Alliance OUI. WPA3 v3.5 §14.4 encodes the RSNE Override
        // elements as vendor IEs whose payload after the OUI type is the RSNE
        // Information field, so the RSNE decoder applies unchanged.
        if oui == [0x50, 0x6F, 0x9A], data.count >= 4 {
            let type = data[3]
            let body = Data(data.dropFirst(4))
            switch type {
            case 0x10:
                return (
                    name: "Hotspot 2.0",
                    summary: "Passpoint / Hotspot 2.0 element",
                    detailLines: [
                        "Passpoint (Hotspot 2.0) vendor element",
                        "Payload: \(body.count) bytes",
                    ]
                )
            case 0x1C:
                guard body.count >= 6 else {
                    let raw = hexString(body)
                    return (name: "OWE Transition", summary: "Raw: \(raw)", detailLines: ["Raw: \(raw)"])
                }
                let bssid = body.prefix(6).map { String(format: "%02x", $0) }.joined(separator: ":")
                let ssid = decodeSSID(Data(body.dropFirst(6)))
                return (
                    name: "OWE Transition",
                    summary: "OWE transition BSSID \(bssid)",
                    detailLines: [
                        "Transition BSSID: \(bssid)",
                        "Transition SSID: \(ssid.isEmpty ? "<Hidden>" : ssid)",
                    ]
                )
            case 0x1F:
                return (
                    name: "SAE-PK",
                    summary: "SAE Public Key",
                    detailLines: [
                        "SAE-PK element",
                        "Encrypted modifier: \(body.count) bytes",
                    ]
                )
            case 0x29, 0x2A:
                let label = type == 0x29 ? "RSNE Override" : "RSNE Override 2"
                guard let rsn = parseRsn(body) else {
                    let raw = hexString(body)
                    return (name: label, summary: "Raw: \(raw)", detailLines: ["Raw: \(raw)"])
                }
                var lines: [String] = [
                    "Group Cipher: \(rsn.groupCipher)",
                    "Pairwise Cipher(s): \(rsn.pairwise.isEmpty ? "-" : rsn.pairwise.joined(separator: ", "))",
                    "AKM Suite(s): \(rsn.akms.isEmpty ? "-" : rsn.akms.joined(separator: ", "))",
                ]
                if !rsn.capabilities.isEmpty {
                    lines.append("RSN Capabilities: \(rsn.capabilities.joined(separator: ", "))")
                }
                lines.append("Overrides the RSNE cipher/AKM lists for capable clients")
                return (name: label, summary: rsn.summary, detailLines: lines)
            case 0x2B:
                let rsnxe = decodeRsnxe(body)
                return (
                    name: "RSNXE Override",
                    summary: rsnxe.summary,
                    detailLines: rsnxe.detailLines + [
                        "Overrides the RSNXE capabilities for capable clients"
                    ]
                )
            case 0x23:
                let capabilities = decodeWfaCapabilities(body)
                return (
                    name: "WFA Capabilities",
                    summary: capabilities.summary,
                    detailLines: capabilities.detailLines
                )
            case 0x2C:
                guard let variant = body.first else {
                    return (name: "RSN Selection", summary: "Empty", detailLines: ["Empty"])
                }
                let value = String(format: "0x%02X", variant)
                return (
                    name: "RSN Selection",
                    summary: "Variant \(value)",
                    detailLines: [
                        "Variant: \(value)",
                        "Tells the AP which RSNE/RSNOE variant the client selected",
                    ]
                )
            default:
                break
            }
        }

        return (name: vendorName, summary: vendorName, detailLines: ["Vendor: \(vendorName)"])
    }

    /// Wi-Fi Alliance Capabilities element (OUI 50-6F-9A, type 0x23), used by
    /// Wi-Fi QoS Management. Bits 0–2 of the Capabilities field are defined;
    /// the rest is reserved and shown only as a raw count.
    private static func decodeWfaCapabilities(_ data: Data) -> (summary: String, detailLines: [String]) {
        guard let first = data.first else {
            return ("WFA Capabilities: empty", ["Empty"])
        }
        let flags: [(UInt8, String)] = [
            (1 << 0, "QoS Management DSCP Policy"),
            (1 << 1, "Unsolicited DSCP Policy"),
            (1 << 2, "Non-EHT SCS Traffic Description"),
        ]
        let enabled = flags.filter { first & $0.0 != 0 }.map(\.1)
        let reserved = data.count > 1 ? " · \(data.count - 1) extra octet(s)" : ""
        return (
            enabled.isEmpty ? "WFA Capabilities: none" : "WFA Capabilities: \(enabled.joined(separator: ", "))",
            [
                "Capabilities: \(enabled.isEmpty ? "none advertised" : enabled.joined(separator: ", "))",
                "Bitmap: \(hexString(data))" + reserved,
            ]
        )
    }

    private struct RsnxeInfo {
        let summary: String
        let detailLines: [String]
    }

    /// RSNXE Information field: the low nibble of the first octet is the field
    /// length minus one, and the capability bits start in the same octet.
    private static func rsnxeCapabilities(
        _ data: Data
    ) -> (h2e: Bool, pk: Bool, summary: String, lines: [String]) {
        guard let first = data.first else {
            return (false, false, "RSNXE: empty", ["Empty"])
        }
        let fieldLength = Int(first & 0x0F) + 1
        let available = min(fieldLength, data.count)
        var capabilities: UInt32 = 0
        for (index, byte) in data.prefix(available).enumerated() where index < 4 {
            capabilities |= UInt32(byte) << (8 * index)
        }
        let h2e = capabilities & (1 << 5) != 0
        let pk = capabilities & (1 << 6) != 0
        let mapping: [(UInt32, String)] = [
            (1 << 4, "Protected TWT"),
            (1 << 5, "SAE Hash-to-Element"),
            (1 << 6, "SAE-PK"),
            (1 << 7, "Protected WUR"),
            (1 << 8, "Secure LTF"),
            (1 << 9, "Secure RTT"),
            (1 << 10, "URNM-MFPR-X20"),
            (1 << 11, "Protected Announcement"),
            (1 << 12, "PBAC"),
            (1 << 21, "SSID Protection"),
            (1 << 27, "Association Frame Encryption"),
            (1 << 28, "802.1X in Auth Frames"),
            (1 << 29, "PMKSA Caching Privacy"),
        ]
        let flags = mapping.filter { capabilities & $0.0 != 0 }.map(\.1)
        let summary = flags.isEmpty ? "RSNXE: no extended capabilities" : "RSNXE: \(flags.joined(separator: ", "))"
        var lines = [
            "Field length: \(fieldLength) byte\(fieldLength == 1 ? "" : "s")",
            "Capabilities: \(flags.isEmpty ? "none advertised" : flags.joined(separator: ", "))",
        ]
        if available < fieldLength {
            lines.append("Payload truncated: \(available) of \(fieldLength) bytes")
        }
        return (h2e, pk, summary, lines)
    }

    private static func decodeRsnxe(_ data: Data) -> RsnxeInfo {
        guard let first = data.first else {
            return RsnxeInfo(summary: "Empty", detailLines: ["Empty"])
        }
        let fieldLength = Int(first & 0x0F) + 1
        let available = min(fieldLength, data.count)
        var capabilities: UInt32 = 0
        for (index, byte) in data.prefix(available).enumerated() where index < 4 {
            capabilities |= UInt32(byte) << (8 * index)
        }
        let flags: [(UInt32, String)] = [
            (1 << 4, "Protected TWT"),
            (1 << 5, "SAE Hash-to-Element"),
            (1 << 6, "SAE-PK"),
            (1 << 7, "Protected WUR"),
            (1 << 8, "Secure LTF"),
            (1 << 9, "Secure RTT"),
            (1 << 10, "URNM-MFPR-X20"),
            (1 << 11, "Protected Announcement"),
            (1 << 12, "PBAC"),
            (1 << 21, "SSID Protection"),
            (1 << 27, "Association Frame Encryption"),
            (1 << 28, "802.1X in Auth Frames"),
            (1 << 29, "PMKSA Caching Privacy"),
        ]
        let enabled = flags.filter { capabilities & $0.0 != 0 }.map(\.1)
        var lines = [
            "Field length: \(fieldLength) byte\(fieldLength == 1 ? "" : "s")",
            "Capabilities: \(enabled.isEmpty ? "none advertised" : enabled.joined(separator: ", "))",
        ]
        if available < fieldLength {
            lines.append("Payload truncated: \(available) of \(fieldLength) bytes")
        }
        return RsnxeInfo(
            summary: enabled.isEmpty
                ? "RSNXE Override: no extended capabilities"
                : "RSNXE Override: \(enabled.joined(separator: ", "))",
            detailLines: lines
        )
    }

    private struct WpsInfo {
        let summary: String
        let detailLines: [String]
        let state: String?
        let locked: Bool?
        let selectedRegistrar: Bool?
        let configMethods: [String]?
        let version2: UInt8?
    }

    private static func wpsString(_ data: Data, maxLength: Int) -> String? {
        var bytes = data.prefix(maxLength)
        while bytes.last == 0 { bytes = bytes.dropLast() }
        guard !bytes.isEmpty else { return nil }
        return String(decoding: bytes, as: UTF8.self)
    }

    private static func decodeWpsAttributes(_ data: Data) -> WpsInfo {
        var index = 0
        var configured: Bool? = nil
        var state: String? = nil
        var locked: Bool? = nil
        var selectedRegistrar: Bool? = nil
        var devicePasswordID: UInt16? = nil
        var deviceName: String? = nil
        var configMethods: UInt16? = nil
        var manufacturer: String? = nil
        var modelName: String? = nil
        var modelNumber: String? = nil
        var serialNumber: String? = nil
        var primaryDeviceType: String? = nil
        var version2: UInt8? = nil
        var isAccessPoint: Bool = false
        var malformed = false

        while index + 4 <= data.count {
            let type = UInt16(data[index]) << 8 | UInt16(data[index + 1])
            let length = Int(UInt16(data[index + 2]) << 8 | UInt16(data[index + 3]))
            index += 4
            guard index + length <= data.count else {
                malformed = true
                break
            }
            let value = data.subdata(in: index..<(index + length))
            index += length

            switch type {
            case 0x1044:
                guard value.count == 1 else { malformed = true; continue }
                switch value[0] {
                case 0x01: state = "Not configured"; configured = false
                case 0x02: state = "Configured"; configured = true
                default: state = "Unknown"
                }
            case 0x1057:
                guard value.count == 1 else { malformed = true; continue }
                if value[0] == 0x00 {
                    locked = false
                } else if value[0] == 0x01 {
                    locked = true
                } else {
                    malformed = true
                }
            case 0x1041:
                guard value.count == 1 else { malformed = true; continue }
                if value[0] == 0x00 {
                    selectedRegistrar = false
                } else if value[0] == 0x01 {
                    selectedRegistrar = true
                } else {
                    malformed = true
                }
            case 0x1012:
                guard value.count == 2 else { malformed = true; continue }
                devicePasswordID = UInt16(value[0]) << 8 | UInt16(value[1])
            case 0x1011:
                deviceName = wpsString(value, maxLength: 32)
            case 0x1008:
                guard value.count == 2 else { malformed = true; continue }
                configMethods = UInt16(value[0]) << 8 | UInt16(value[1])
            case 0x1021:
                manufacturer = wpsString(value, maxLength: 64)
            case 0x1023:
                modelName = wpsString(value, maxLength: 32)
            case 0x1024:
                modelNumber = wpsString(value, maxLength: 32)
            case 0x1042:
                serialNumber = wpsString(value, maxLength: 32)
            case 0x1054:
                if let parsed = decodePrimaryDeviceType(value) {
                    primaryDeviceType = parsed.label
                    isAccessPoint = parsed.isAccessPoint
                }
            case 0x1049:
                if value.count >= 4, value[0] == 0x00, value[1] == 0x37, value[2] == 0x2A {
                    var sub = 3
                    while sub + 2 <= value.count {
                        let subID = value[sub]
                        let subLen = Int(value[sub + 1])
                        sub += 2
                        guard sub + subLen <= value.count else { break }
                        if subID == 0x00, subLen == 1 { version2 = value[sub] }
                        sub += subLen
                    }
                }
            default:
                continue
            }
        }

        if malformed {
            return WpsInfo(
                summary: "Wi-Fi Protected Setup (WPS); malformed attributes",
                detailLines: ["WPS attributes are truncated or malformed"],
                state: nil, locked: nil, selectedRegistrar: nil, configMethods: nil, version2: nil)
        }

        var summary = "Wi-Fi Protected Setup (WPS)"
        if let state { summary += "; \(state)" } else if configured == true { summary += "; Configured" }
        if locked == true { summary += "; Setup locked" }
        if selectedRegistrar == true { summary += "; Registrar selected" }
        if isAccessPoint { summary += "; AP" }
        if let modelName, !modelName.isEmpty {
            summary += "; \(modelName)"
        }
        var detailLines: [String] = [summary]
        if let state { detailLines.append("WPS State: \(state)") }
        if let locked { detailLines.append("AP Setup Locked: \(locked ? "yes" : "no")") }
        if let selectedRegistrar { detailLines.append("Selected Registrar: \(selectedRegistrar ? "yes" : "no")") }
        if let devicePasswordID {
            detailLines.append("Device Password ID: \(wpsDevicePasswordLabel(devicePasswordID))")
        }
        if let version2 { detailLines.append("WPS Version2: 0x\(String(format: "%02X", version2))") }
        if let manufacturer, !manufacturer.isEmpty {
            detailLines.append("Manufacturer: \(manufacturer)")
        }
        if let modelName, !modelName.isEmpty {
            detailLines.append("Model: \(modelName)")
        }
        if let modelNumber, !modelNumber.isEmpty {
            detailLines.append("Model Number: \(modelNumber)")
        }
        if let serialNumber, !serialNumber.isEmpty {
            detailLines.append("Serial Number: \(serialNumber)")
        }
        if let deviceName, !deviceName.isEmpty {
            detailLines.append("Device Name: \(deviceName)")
        }
        if let primaryDeviceType, !primaryDeviceType.isEmpty {
            detailLines.append("Primary Device Type: \(primaryDeviceType)")
        }
        let methodLabels = configMethods.map(decodeWpsConfigMethods) ?? []
        if !methodLabels.isEmpty {
            detailLines.append("Methods: \(methodLabels.joined(separator: ", "))")
        }
        return WpsInfo(
            summary: summary, detailLines: detailLines, state: state, locked: locked,
            selectedRegistrar: selectedRegistrar, configMethods: methodLabels.isEmpty ? nil : methodLabels,
            version2: version2)
    }

    private static func wpsDevicePasswordLabel(_ id: UInt16) -> String {
        switch id {
        case 0x0000: return "Default (PIN)"
        case 0x0001: return "User-specified"
        case 0x0002: return "Machine-specified"
        case 0x0003: return "Rekey"
        case 0x0004: return "PushButton"
        case 0x0005: return "Registrar-specified"
        case 0x0007: return "NFC connection handover"
        case 0x0008: return "P2PS"
        default: return "Out-of-band (0x\(String(format: "%04X", id)))"
        }
    }

    private static func decodeWpsConfigMethods(_ methods: UInt16) -> [String] {
        let mapping: [(UInt16, String)] = [
            (0x0001, "USB"),
            (0x0002, "Ethernet"),
            (0x0004, "Label"),
            (0x0008, "Display"),
            (0x0010, "Ext NFC Token"),
            (0x0020, "Int NFC Token"),
            (0x0040, "NFC Interface"),
            (0x0080, "PushButton"),
            (0x0100, "Keypad"),
            (0x0200, "Virtual PushButton"),
            (0x0400, "Physical PushButton"),
            (0x1000, "P2PS"),
            (0x2000, "Virtual Display"),
            (0x4000, "Physical Display"),
        ]
        return mapping.compactMap { (bit, label) in
            (methods & bit) != 0 ? label : nil
        }
    }

    private static func decodePrimaryDeviceType(_ data: Data) -> (label: String, isAccessPoint: Bool)? {
        guard data.count >= 8 else { return nil }
        let category = UInt16(data[0]) << 8 | UInt16(data[1])
        let subCategory = UInt16(data[6]) << 8 | UInt16(data[7])
        let categoryLabel: String
        switch category {
        case 1: categoryLabel = "Computer"
        case 2: categoryLabel = "Input Device"
        case 3: categoryLabel = "Printers/Scanners"
        case 4: categoryLabel = "Camera"
        case 5: categoryLabel = "Storage"
        case 6: categoryLabel = "Network Infrastructure"
        case 7: categoryLabel = "Display"
        case 8: categoryLabel = "Multimedia"
        case 9: categoryLabel = "Gaming"
        case 10: categoryLabel = "Telephone"
        default: categoryLabel = "Other"
        }
        let isAccessPoint = (category == 6 && subCategory == 1)
        let label = "\(categoryLabel) (Subcategory \(subCategory))"
        return (label, isAccessPoint)
    }

    private static func decodeMultipleBssid(_ data: Data) -> (summary: String, detailLines: [String]) {
        guard let first = data.first else {
            return ("Multiple BSSID (empty)", ["Raw: \(hexString(data))"])
        }
        let indicator = min(Int(first), 8)
        let capacity = 1 << indicator
        var offset = 1
        var profileIndices: [Int] = []
        while offset + 2 <= data.count {
            let subelementID = Int(data[offset])
            let length = Int(data[offset + 1])
            offset += 2
            guard offset + length <= data.count else { break }
            let payload = data.subdata(in: offset..<(offset + length))
            if subelementID == 0 {
                profileIndices.append(bssidIndex(in: payload) ?? profileIndices.count + 1)
            }
            offset += length
        }

        var lines = [
            "Max BSSID Indicator: \(indicator) (up to \(capacity) BSSIDs)",
            "Non-transmitted profiles: \(profileIndices.count)",
        ]
        lines += profileIndices.enumerated().map { position, index in
            "Profile \(position + 1) · BSSID index \(index)"
        }
        if profileIndices.isEmpty { lines.append("Raw: \(hexString(data))") }
        let summary =
            "Up to \(capacity) BSSIDs"
            + (profileIndices.isEmpty
                ? "" : " · \(profileIndices.count) profile\(profileIndices.count == 1 ? "" : "s")")
        return (summary, lines)
    }

    /// Element 85 inside a non-transmitted profile carries the BSSID index.
    private static func bssidIndex(in profile: Data) -> Int? {
        var offset = 0
        while offset + 2 <= profile.count {
            let elementID = Int(profile[offset])
            let length = Int(profile[offset + 1])
            offset += 2
            guard offset + length <= profile.count else { return nil }
            if elementID == 85, length >= 1 {
                return Int(profile[offset])
            }
            offset += length
        }
        return nil
    }

    private static func decodeBssLoad(_ data: Data) -> (summary: String, detailLines: [String]) {
        guard data.count >= 5 else {
            return ("BSS Load (truncated)", ["BSS Load element is truncated; raw: \(hexString(data))"])
        }
        let stations = Int(UInt16(data[0]) | (UInt16(data[1]) << 8))
        let rawUtilization = Int(data[2])
        let percent = Int((Double(rawUtilization) * 100.0 / 255.0).rounded())
        let admission = Int(UInt16(data[3]) | (UInt16(data[4]) << 8))
        let summary =
            "\(stations) stations · \(percent)% channel utilization (AP-reported)"
        var lines = [
            "Station count: \(stations) (AP-reported)",
            "Channel utilization: \(percent)% (raw \(rawUtilization)/255, AP-reported)",
            "Available admission capacity: \(admission) (32 µs/s units; 0 means not available)",
        ]
        if data.count > 5 {
            lines.append("Trailing bytes ignored: \(data.count - 5)")
        }
        return (summary, lines)
    }

    private static func decodeWmm(_ data: Data) -> (summary: String, detailLines: [String]) {
        guard let subtype = data.first else {
            return ("Wireless Multimedia (WMM)", ["WMM: empty element"])
        }
        if subtype == 0 {
            var lines = ["WMM: Information element"]
            if data.count >= 3 {
                let qos = data[2]
                lines.append("U-APSD: \((qos & 0x80) != 0 ? "yes" : "no")")
                lines.append("Parameter set count: \(Int(qos & 0x0F))")
            }
            return ("Wireless Multimedia (WMM)", lines)
        }
        guard subtype == 1, data.count >= 20 else {
            return ("Wireless Multimedia (WMM)", ["WMM: Parameter element (truncated)"])
        }
        let qos = data[2]
        let uapsd = (qos & 0x80) != 0
        let names = ["BE", "BK", "VI", "VO"]
        var lines = [
            "WMM: Parameter element",
            "U-APSD: \(uapsd ? "yes" : "no")",
        ]
        for index in 0..<4 {
            let base = 4 + index * 4
            let aifsnByte = data[base]
            let ecw = data[base + 1]
            let txop = Int(UInt16(data[base + 2]) | (UInt16(data[base + 3]) << 8))
            let aifsn = Int(aifsnByte & 0x0F)
            let acm = (aifsnByte & 0x10) != 0
            let aci = Int((aifsnByte >> 5) & 0x03)
            let ecwMin = Int(ecw & 0x0F)
            let ecwMax = Int((ecw >> 4) & 0x0F)
            lines.append(
                "WMM \(names[index]): AIFSN \(aifsn), ECW \(ecwMin)-\(ecwMax), TXOP \(txop), ACI \(aci)"
                    + (acm ? ", ACM" : ""))
        }
        return ("Wireless Multimedia (WMM)", lines)
    }

    private static func decodeExtendedBssLoad(_ data: Data) -> (summary: String, detailLines: [String]) {
        guard data.count >= 6 else {
            return ("Extended BSS Load (truncated)", ["Raw: \(hexString(data))"])
        }
        let muMimoStations = Int(UInt16(data[0]) | (UInt16(data[1]) << 8))
        func percent(_ byte: UInt8) -> Int { Int((Double(byte) * 100.0 / 255.0).rounded()) }
        let underutilization = percent(data[2])
        let secondary20 = percent(data[3])
        let secondary40 = percent(data[4])
        let secondary80 = percent(data[5])
        let summary = "\(muMimoStations) MU-MIMO STAs · \(underutilization)% stream underutilization"
        let lines = [
            "MU-MIMO capable STAs: \(muMimoStations)",
            "Spatial stream underutilization: \(underutilization)%",
            "Secondary 20 MHz utilization: \(secondary20)%",
            "Secondary 40 MHz utilization: \(secondary40)%",
            "Secondary 80 MHz utilization: \(secondary80)%",
        ]
        return (summary, lines)
    }

    private static func parseBssLoad(_ data: Data) -> (stationCount: Int?, channelUtilization: Int?) {
        guard data.count >= 5 else { return (nil, nil) }
        let stationCount = Int(UInt16(data[0]) | (UInt16(data[1]) << 8))
        let utilizationRaw = Double(data[2])
        let utilizationPercent = Int(round(utilizationRaw * 100.0 / 255.0))
        return (stationCount, utilizationPercent)
    }

    private struct RsnInfo {
        let summary: String
        let fastTransition: Bool
        let pmfRequired: Bool
        let pmfCapable: Bool
        let groupCipher: String
        let pairwise: [String]
        let akms: [String]
        let capabilities: [String]
        let groupManagementCipher: String?
    }

    private static func parseRsn(_ data: Data) -> RsnInfo? {
        var offset = 0
        guard data.count >= 4 else { return nil }

        func readUInt16() -> UInt16? {
            guard offset + 2 <= data.count else { return nil }
            let value = UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
            offset += 2
            return value
        }

        func readSuite() -> (String, UInt8)? {
            guard offset + 4 <= data.count else { return nil }
            let oui = [data[offset], data[offset + 1], data[offset + 2]]
            let type = data[offset + 3]
            offset += 4
            return (cipherSuiteName(oui: oui, type: type), type)
        }

        _ = readUInt16()  // version
        guard let (groupCipher, _) = readSuite() else { return nil }
        guard let pairwiseCount = readUInt16() else { return nil }

        var pairwise: [String] = []
        for _ in 0..<pairwiseCount {
            if let (cipher, _) = readSuite() { pairwise.append(cipher) }
        }

        guard let akmCount = readUInt16() else { return nil }
        var akms: [String] = []
        var fastTransition = false
        for _ in 0..<akmCount {
            guard offset + 4 <= data.count else { break }
            let oui = [data[offset], data[offset + 1], data[offset + 2]]
            let type = data[offset + 3]
            offset += 4
            let akmName = akmSuiteName(oui: oui, type: type)
            akms.append(akmName)
            if type == 3 || type == 4 || type == 9 {
                fastTransition = true
            }
        }

        var capabilities: [String] = []
        var pmfRequired = false
        var pmfCapable = false
        if offset + 2 <= data.count {
            let caps = UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8)
            if (caps & 0x0001) != 0 { capabilities.append("PreAuth") }
            if (caps & 0x0002) != 0 { capabilities.append("No Pairwise") }
            let ptksa = (caps >> 2) & 0x3
            let gtksa = (caps >> 4) & 0x3
            if ptksa > 0 { capabilities.append("PTKSA Replay: \(ptksa)") }
            if gtksa > 0 { capabilities.append("GTKSA Replay: \(gtksa)") }
            let mfpr = (caps & 0x0040) != 0
            let mfpc = (caps & 0x0080) != 0
            pmfRequired = mfpr
            pmfCapable = mfpc || mfpr
            if mfpc { capabilities.append("PMF Capable") }
            if mfpr { capabilities.append("PMF Required") }
            if (caps & 0x0100) != 0 { capabilities.append("Joint Multi-band RSNA") }
            if (caps & 0x0800) != 0 { capabilities.append("OCV") }
            offset += 2
        }

        var groupManagementCipher: String? = nil
        if offset + 4 == data.count,
            data[offset] == 0x00, data[offset + 1] == 0x0F, data[offset + 2] == 0xAC
        {
            // Beacon shape: GMCS follows capabilities without a PMKID count.
            groupManagementCipher = cipherSuiteName(
                oui: [data[offset], data[offset + 1], data[offset + 2]], type: data[offset + 3])
        } else if offset + 2 <= data.count {
            let pmkidCount = Int(UInt16(data[offset]) | (UInt16(data[offset + 1]) << 8))
            offset += 2
            if pmkidCount <= (data.count - offset) / 16 {
                offset += pmkidCount * 16
            } else {
                offset = data.count
            }
            if offset + 4 <= data.count,
                data[offset] == 0x00, data[offset + 1] == 0x0F, data[offset + 2] == 0xAC
            {
                groupManagementCipher = cipherSuiteName(
                    oui: [data[offset], data[offset + 1], data[offset + 2]],
                    type: data[offset + 3])
            }
        }

        let summary =
            "Group Cipher: \(groupCipher); Pairwise Cipher(s): \(pairwise.isEmpty ? "-" : pairwise.joined(separator: ", ")); AKM Suite(s): \(akms.isEmpty ? "-" : akms.joined(separator: ", "))"
        return RsnInfo(
            summary: summary,
            fastTransition: fastTransition,
            pmfRequired: pmfRequired,
            pmfCapable: pmfCapable,
            groupCipher: groupCipher,
            pairwise: pairwise,
            akms: akms,
            capabilities: capabilities,
            groupManagementCipher: groupManagementCipher
        )
    }

    private static func cipherSuiteName(oui: [UInt8], type: UInt8) -> String {
        let isStandard = oui == [0x00, 0x0F, 0xAC]
        if isStandard {
            switch type {
            case 1: return "WEP-40"
            case 2: return "TKIP"
            case 4: return "CCMP-128"
            case 5: return "WEP-104"
            case 8: return "GCMP-128"
            case 9: return "GCMP-256"
            case 10: return "CCMP-256"
            case 6: return "BIP-CMAC-128"
            case 11: return "BIP-GMAC-128"
            case 12: return "BIP-GMAC-256"
            case 13: return "BIP-CMAC-256"
            default: return "Unknown"
            }
        }
        return "Vendor"
    }

    private static func akmSuiteName(oui: [UInt8], type: UInt8) -> String {
        let isStandard = oui == [0x00, 0x0F, 0xAC]
        if isStandard {
            switch type {
            case 1: return "802.1X"
            case 2: return "PSK"
            case 3: return "FT 802.1X"
            case 4: return "FT PSK"
            case 5: return "802.1X SHA-256"
            case 6: return "PSK SHA-256"
            case 8: return "SAE"
            case 9: return "FT SAE"
            case 18: return "OWE"
            case 19: return "FT 802.1X SHA-384"
            case 20: return "FT PSK SHA-384"
            case 24: return "SAE-EXT-KEY"
            case 25: return "FT-SAE-EXT-KEY"
            default: return "Unknown"
            }
        }
        return "Vendor"
    }

    private static func defaultElementName(for id: Int) -> String {
        switch id {
        case 11: return "BSS Load"
        case 71: return "Multiple BSSID"
        case 193: return "Extended BSS Load"
        case 50: return "Extended Supported Rates"
        case 42: return "ERP"
        default: return "Element \(id)"
        }
    }

    private static func hexString(_ data: Data, limit: Int = 64) -> String {
        let bytes = data.prefix(limit)
        let hex = bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
        if data.count > limit { return "\(hex) …" }
        return hex
    }
}
