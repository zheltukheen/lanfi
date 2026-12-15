import Foundation

/// A mobile carrier identified the way the 3GPP network does it: a three-digit
/// MCC plus a two- or three-digit MNC. Wi-Fi Calling reaches the carrier's
/// evolved packet data gateway at a name derived from that pair, so the pair is
/// all a check needs.
public struct WiFiCallingCarrier: Identifiable, Hashable, Sendable {
    /// MCC + zero-padded MNC, e.g. `26201`.
    public var id: String { mcc + mnc }
    public let name: String
    public let country: String
    public let mcc: String
    public let mnc: String

    /// The public 3GPP ePDG name (3GPP TS 23.003): the MNC is zero-padded to
    /// three digits, so a two-digit MNC 01 becomes `mnc001`.
    public var epdgHost: String {
        "epdg.epc.mnc\(Self.paddedMNC(mnc)).mcc\(mcc).pub.3gppnetwork.org"
    }

    /// Older or unusual networks publish the operator name form instead; both
    /// are tried, and the first that resolves is reported.
    public var operatorHost: String {
        "epdg.epc.mnc\(mnc).mcc\(mcc).pub.3gppnetwork.org"
    }

    public var hosts: [String] {
        operatorHost == epdgHost ? [epdgHost] : [epdgHost, operatorHost]
    }

    public var label: String { "\(name) · \(country) \(mcc)/\(mnc)" }

    public static func paddedMNC(_ mnc: String) -> String {
        mnc.count >= 3 ? mnc : String(repeating: "0", count: 3 - mnc.count) + mnc
    }

    /// MCC is three digits, MNC two or three; anything else cannot form a name.
    public static func isValid(mcc: String, mnc: String) -> Bool {
        mcc.count == 3 && mnc.count >= 2 && mnc.count <= 3
            && mcc.allSatisfy(\.isNumber) && mnc.allSatisfy(\.isNumber)
    }

    public init(name: String, country: String, mcc: String, mnc: String) {
        self.name = name
        self.country = country
        self.mcc = mcc
        self.mnc = mnc
    }

    /// Carrier presets for the countries LanFi's five locales cover, plus a few
    /// networks known to publish Wi-Fi Calling. Names are brands and stay
    /// untranslated.
    public static let presets: [WiFiCallingCarrier] = [
        WiFiCallingCarrier(name: "Telekom", country: "DE", mcc: "262", mnc: "01"),
        WiFiCallingCarrier(name: "Vodafone", country: "DE", mcc: "262", mnc: "02"),
        WiFiCallingCarrier(name: "O2", country: "DE", mcc: "262", mnc: "07"),
        WiFiCallingCarrier(name: "Orange", country: "FR", mcc: "208", mnc: "01"),
        WiFiCallingCarrier(name: "SFR", country: "FR", mcc: "208", mnc: "10"),
        WiFiCallingCarrier(name: "Bouygues", country: "FR", mcc: "208", mnc: "20"),
        WiFiCallingCarrier(name: "Free", country: "FR", mcc: "208", mnc: "15"),
        WiFiCallingCarrier(name: "MTS", country: "RU", mcc: "250", mnc: "01"),
        WiFiCallingCarrier(name: "MegaFon", country: "RU", mcc: "250", mnc: "02"),
        WiFiCallingCarrier(name: "Beeline", country: "RU", mcc: "250", mnc: "99"),
        WiFiCallingCarrier(name: "Tele2", country: "RU", mcc: "250", mnc: "20"),
        WiFiCallingCarrier(name: "China Mobile", country: "CN", mcc: "460", mnc: "00"),
        WiFiCallingCarrier(name: "China Unicom", country: "CN", mcc: "460", mnc: "01"),
        WiFiCallingCarrier(name: "China Telecom", country: "CN", mcc: "460", mnc: "03"),
        WiFiCallingCarrier(name: "EE", country: "GB", mcc: "234", mnc: "30"),
        WiFiCallingCarrier(name: "Vodafone UK", country: "GB", mcc: "234", mnc: "15"),
        WiFiCallingCarrier(name: "O2 UK", country: "GB", mcc: "234", mnc: "10"),
        WiFiCallingCarrier(name: "Verizon", country: "US", mcc: "310", mnc: "012"),
        WiFiCallingCarrier(name: "AT&T", country: "US", mcc: "310", mnc: "410"),
        WiFiCallingCarrier(name: "T-Mobile", country: "US", mcc: "310", mnc: "260"),
        WiFiCallingCarrier(name: "Movistar", country: "ES", mcc: "214", mnc: "07"),
        WiFiCallingCarrier(name: "Vodafone ES", country: "ES", mcc: "214", mnc: "01"),
        WiFiCallingCarrier(name: "TIM", country: "IT", mcc: "222", mnc: "01"),
        WiFiCallingCarrier(name: "Vodafone IT", country: "IT", mcc: "222", mnc: "10"),
    ]
}
