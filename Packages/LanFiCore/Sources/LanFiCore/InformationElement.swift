import Foundation

/// One decoded 802.11 information element from a beacon or probe response.
public struct InformationElement: Identifiable, Equatable, Codable, Sendable {
    public let id: String
    public let elementId: Int
    public let length: Int
    public let name: String
    public let summary: String
    public let detailLines: [String]
    public let rawHex: String

    public var displayId: String { "\(elementId)" }

    public init(
        id: String,
        elementId: Int,
        length: Int,
        name: String,
        summary: String,
        detailLines: [String],
        rawHex: String
    ) {
        self.id = id
        self.elementId = elementId
        self.length = length
        self.name = name
        self.summary = summary
        self.detailLines = detailLines
        self.rawHex = rawHex
    }
}
