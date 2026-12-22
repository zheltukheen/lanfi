import Foundation

/// Derives the BSS operating channel width from the operation elements in a
/// beacon, the way 802.11 defines it: each generation either states an absolute
/// width or inherits the width below it.
///
/// The rules follow 802.11ac Table 10-19 (HT and VHT combine), the 6 GHz
/// Operation Information field of HE Operation (802.11ax) and the EHT Operation
/// control field (802.11be). A missing layer is reported as unknown, never as
/// a guessed width, and only a contradiction between layers is a defect: a
/// VHT width of 0 is normal and means "use the HT width", not "no VHT".
public struct ChannelWidthAudit: Equatable, Codable, Sendable {

    public enum Band: String, Codable, Sendable {
        case band24
        case band5
        case band6
        case unknown
    }

    /// Which element supplied `effectiveMHz`.
    public enum Source: String, Codable, Sendable {
        case eht
        case he6GHz
        case vht
        case ht
        case legacy
    }

    /// A contradiction between two elements that both describe the same BSS.
    public enum Defect: String, Codable, Sendable, CaseIterable {
        case htWidthWithoutSecondary
        case secondaryWithoutHTWidth
        case vhtWithoutHT
        case vhtWiderThanHT
        case vhtReservedWidth
        case ehtReservedWidth
        case eht320Outside6GHz
        case eht320WithoutSecondSegment
        case htOrVHTOnSixGHz
        case sixGHzInfoOnLegacyBand
        case sixGHzInfoMissing
    }

    public let effectiveMHz: Int?
    public let source: Source?
    public let htWidthMHz: Int?
    public let vhtWidthMHz: Int?
    public let heSixGHzWidthMHz: Int?
    public let ehtWidthMHz: Int?
    /// VHT width 3 is 80+80, two segments rather than one wider channel.
    public let eightPlusEight: Bool
    public let defects: [Defect]

    public static let unknown = ChannelWidthAudit(
        effectiveMHz: nil, source: nil, htWidthMHz: nil, vhtWidthMHz: nil,
        heSixGHzWidthMHz: nil, ehtWidthMHz: nil, eightPlusEight: false, defects: [])

    public init(
        effectiveMHz: Int?,
        source: Source?,
        htWidthMHz: Int?,
        vhtWidthMHz: Int?,
        heSixGHzWidthMHz: Int?,
        ehtWidthMHz: Int?,
        eightPlusEight: Bool,
        defects: [Defect]
    ) {
        self.effectiveMHz = effectiveMHz
        self.source = source
        self.htWidthMHz = htWidthMHz
        self.vhtWidthMHz = vhtWidthMHz
        self.heSixGHzWidthMHz = heSixGHzWidthMHz
        self.ehtWidthMHz = ehtWidthMHz
        self.eightPlusEight = eightPlusEight
        self.defects = defects
    }

    public static func inspect(elements: [InformationElement], band: Band) -> ChannelWidthAudit {
        let ht = htOperation(in: elements)
        let vht = vhtOperation(in: elements)
        let he = heOperationPayload(in: elements)
        let six = he.flatMap { SixGHzOperationInfo.parse(heOperationPayload: $0) }
        let eht = ehtOperation(in: elements)

        // MARK: HT

        var defects: [Defect] = []
        var htWidth: Int?
        if let ht {
            let widthBit = (ht.info & 0x04) != 0
            let secondary = Int(ht.info & 0x03)
            let hasSecondary = secondary == 1 || secondary == 3
            if widthBit && !hasSecondary {
                defects.append(.htWidthWithoutSecondary)
            }
            if !widthBit && hasSecondary {
                defects.append(.secondaryWithoutHTWidth)
            }
            // The bit alone says 20 or "more than 20"; the secondary offset
            // tells whether that means 40 MHz.
            htWidth = widthBit && hasSecondary ? 40 : 20
        }

        // MARK: VHT

        var vhtWidth: Int?
        var eightPlusEight = false
        if let vht {
            switch vht {
            case 0: vhtWidth = htWidth
            case 1: vhtWidth = 80
            case 2: vhtWidth = 160
            case 3:
                vhtWidth = nil
                eightPlusEight = true
            case 4...: defects.append(.vhtReservedWidth)
            default: break
            }

            if ht == nil && band != .band6 {
                defects.append(.vhtWithoutHT)
            }
            if vht >= 1 && vht <= 3, let ht, (ht.info & 0x04) == 0 {
                defects.append(.vhtWiderThanHT)
            }
        }

        // MARK: 6 GHz (HE)

        var heSixGHzWidth: Int? = six?.widthMHz
        if band == .band6, he != nil, six == nil {
            defects.append(.sixGHzInfoMissing)
            heSixGHzWidth = nil
        }
        if band != .band6, band != .unknown, six != nil {
            defects.append(.sixGHzInfoOnLegacyBand)
            heSixGHzWidth = nil
        }

        // MARK: EHT

        var ehtWidth: Int?
        if let eht {
            if eht.widthCode <= 4 {
                // EHT control bits: 0 = 20, 1 = 40, 2 = 80, 3 = 160, 4 = 320 MHz.
                ehtWidth = [20, 40, 80, 160, 320][Int(eht.widthCode)]
                if eht.widthCode == 4 {
                    if band != .band6 { defects.append(.eht320Outside6GHz) }
                    if eht.centerSegment1 == 0 {
                        defects.append(.eht320WithoutSecondSegment)
                    }
                }
            } else {
                defects.append(.ehtReservedWidth)
            }
        }

        if band == .band6, ht != nil || vht != nil {
            defects.append(.htOrVHTOnSixGHz)
        }

        // MARK: Effective width

        // EHT states the width for EHT stations; without EHT Operation
        // Information it inherits, so the fallback walks down the stack.
        let effective: (Int?, Source?)
        if let ehtWidth {
            effective = (ehtWidth, .eht)
        } else if let heSixGHzWidth {
            effective = (heSixGHzWidth, .he6GHz)
        } else if let vht, vht == 3 {
            effective = (nil, .vht)
        } else if let vhtWidth, let vht, vht == 0, ht != nil {
            // Width 0 means "use the HT width", so the HT element is the source.
            effective = (vhtWidth, .ht)
        } else if let vhtWidth {
            effective = (vhtWidth, .vht)
        } else if let htWidth, ht != nil {
            effective = (htWidth, .ht)
        } else if band != .band6, ht == nil, vht == nil, eht == nil {
            // No HT operation element means a legacy BSS, which is 20 MHz.
            effective = (20, .legacy)
        } else {
            effective = (nil, nil)
        }

        // Stable order keeps the view and the tests readable.
        let ordered = Defect.allCases.filter { defects.contains($0) }

        return ChannelWidthAudit(
            effectiveMHz: effective.0,
            source: effective.1,
            htWidthMHz: htWidth,
            vhtWidthMHz: vhtWidth,
            heSixGHzWidthMHz: heSixGHzWidth,
            ehtWidthMHz: ehtWidth,
            eightPlusEight: eightPlusEight,
            defects: ordered
        )
    }

    // MARK: - Element readers

    private struct HTOperation {
        let info: UInt8
    }

    private static func htOperation(in elements: [InformationElement]) -> HTOperation? {
        guard
            let element = elements.first(where: { $0.elementId == 61 }),
            let data = Data(elementHex: element.rawHex),
            data.count >= 2
        else { return nil }
        return HTOperation(info: data[1])
    }

    /// VHT Operation channel width code, or nil when the element is absent.
    private static func vhtOperation(in elements: [InformationElement]) -> UInt8? {
        guard
            let element = elements.first(where: { $0.elementId == 192 }),
            let data = Data(elementHex: element.rawHex),
            let first = data.first
        else { return nil }
        return first
    }

    /// The payload after the extension ID. A beacon can carry several element
    /// 255 entries (HE Operation, EHT Operation, Multi-Link, UHR), so the first
    /// element is not necessarily the one asked for.
    private static func extensionPayload(
        _ extensionID: UInt8, in elements: [InformationElement]
    ) -> Data? {
        for element in elements where element.elementId == 255 {
            guard let data = Data(elementHex: element.rawHex) else { continue }
            if data.first == extensionID {
                return Data(data.dropFirst())
            }
        }
        return nil
    }

    private static func heOperationPayload(in elements: [InformationElement]) -> Data? {
        extensionPayload(36, in: elements)
    }

    private struct EHTOperation {
        let widthCode: UInt8
        let centerSegment1: UInt8
    }

    private static func ehtOperation(in elements: [InformationElement]) -> EHTOperation? {
        guard let body = extensionPayload(106, in: elements) else { return nil }
        guard body.count >= 8, body[0] & 0x01 != 0 else { return nil }
        return EHTOperation(widthCode: body[5] & 0x07, centerSegment1: body[7])
    }
}
