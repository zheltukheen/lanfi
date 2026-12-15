import Foundation

public struct FilterProfile: Codable, Equatable, Sendable {
    public var version: Int = 1
    public var name: String
    public var searchText: String
    public var band24: Bool
    public var band5: Bool
    public var band6: Bool
    public var other: Bool?
    public var wifi7: Bool?
    public var minSignal: Double
    public var groupMode: String
    public var signalUnit: String

    public init(
        version: Int = 1,
        name: String,
        searchText: String,
        band24: Bool,
        band5: Bool,
        band6: Bool,
        other: Bool? = nil,
        wifi7: Bool? = nil,
        minSignal: Double,
        groupMode: String,
        signalUnit: String
    ) {
        self.version = version
        self.name = name
        self.searchText = searchText
        self.band24 = band24
        self.band5 = band5
        self.band6 = band6
        self.other = other
        self.wifi7 = wifi7
        self.minSignal = minSignal
        self.groupMode = groupMode
        self.signalUnit = signalUnit
    }

    public static func capture(
        name: String,
        searchText: String,
        band24: Bool,
        band5: Bool,
        band6: Bool,
        other: Bool = true,
        wifi7: Bool = true,
        minSignal: Double,
        groupMode: NetworkGroupMode,
        signalUnit: SignalDisplayMode
    ) -> FilterProfile {
        FilterProfile(
            name: name.isEmpty ? "LanFi filter" : name,
            searchText: searchText,
            band24: band24,
            band5: band5,
            band6: band6,
            other: other,
            wifi7: wifi7,
            minSignal: minSignal,
            groupMode: groupMode.rawValue,
            signalUnit: signalUnit.rawValue
        )
    }
}
