import Foundation

/// The fields of the HE Operation element (element 255, extension 36) that a
/// scan can read without a monitor capture.
///
/// The BSS Color Information octet sits right after the three parameters
/// octets: bits 0–5 are the colour, bit 6 marks a partial colour and bit 7 says
/// the colour is disabled. The two flags are easy to swap, and swapping them
/// makes an AP with partial colour look like an AP with colouring turned off.
public struct HEOperationInfo: Equatable, Sendable {
    public let twtRequired: Bool
    public let vhtOperationInfoPresent: Bool
    public let coHostedBSS: Bool
    public let sixGHzOperationInfoPresent: Bool
    public let bssColor: Int
    public let partialBSSColor: Bool
    public let bssColorDisabled: Bool

    public init(
        twtRequired: Bool,
        vhtOperationInfoPresent: Bool,
        coHostedBSS: Bool,
        sixGHzOperationInfoPresent: Bool,
        bssColor: Int,
        partialBSSColor: Bool,
        bssColorDisabled: Bool
    ) {
        self.twtRequired = twtRequired
        self.vhtOperationInfoPresent = vhtOperationInfoPresent
        self.coHostedBSS = coHostedBSS
        self.sixGHzOperationInfoPresent = sixGHzOperationInfoPresent
        self.bssColor = bssColor
        self.partialBSSColor = partialBSSColor
        self.bssColorDisabled = bssColorDisabled
    }

    /// The colour actually used for classification. Colour 0 means "no colour",
    /// and a disabled colour is not used either, so both return nil.
    public var usableColor: Int? {
        bssColor == 0 || bssColorDisabled ? nil : bssColor
    }

    /// `data` is the HE Operation payload **after** the extension ID.
    public static func parse(heOperationPayload data: Data) -> HEOperationInfo? {
        guard data.count >= 4 else { return nil }
        let parameters =
            UInt32(data[0]) | (UInt32(data[1]) << 8) | (UInt32(data[2]) << 16)
        let colorByte = data[3]
        return HEOperationInfo(
            twtRequired: (parameters & (1 << 3)) != 0,
            vhtOperationInfoPresent: (parameters & (1 << 14)) != 0,
            coHostedBSS: (parameters & (1 << 15)) != 0,
            sixGHzOperationInfoPresent: (parameters & (1 << 17)) != 0,
            bssColor: Int(colorByte & 0x3F),
            partialBSSColor: (colorByte & 0x40) != 0,
            bssColorDisabled: (colorByte & 0x80) != 0
        )
    }

    /// Convenience for the UI, where an element keeps the extension ID byte.
    public static func parse(elementRawHex hex: String) -> HEOperationInfo? {
        guard let data = Data(elementHex: hex), data.first == 36 else { return nil }
        return parse(heOperationPayload: Data(data.dropFirst()))
    }
}
