import Foundation

struct ChannelAdvice: Equatable {
    let currentChannel: Int
    let currentWidthMHz: Int
    let currentScore: Int?
    let recommendation: ChannelRecommendation?
    let shouldChange: Bool
    let reason: String
    let routerModel: String?
    /// Limitations that shaped this access-point-specific advice. The
    /// band-wide ranking in Insights ignores them, so the UI names both scopes.
    let generation: WiFiStandard
    let regionCode: String?
    let basis: String
    let isBelowThreshold: Bool
    /// True when the region rules or the current channel/width score are
    /// unknown, so the advice is only preliminary.
    let isPreliminary: Bool

    var targetChannel: Int? { shouldChange ? recommendation?.channel : nil }
}
