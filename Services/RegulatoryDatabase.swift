import Foundation

struct RegulatoryChannel: Hashable {
    let channel: Int
    let isDFS: Bool
}

enum RegulatoryDatabase {
    /// Parsed rules by country. Internal so tests can inject the bundled file,
    /// which does not ship in the test bundle's `Bundle.main`.
    static var database: [String: [Rule]] = loadBundled()

    private static func loadBundled() -> [String: [Rule]] {
        guard let url = Bundle.main.url(forResource: "regulatory-db", withExtension: "txt") else {
            return [:]
        }
        return load(from: url)
    }

    struct Rule: Equatable {
        let low: Double
        let high: Double
        let isDFS: Bool

        private static let tolerance = 0.001

        func contains(_ frequency: Double) -> Bool {
            frequency >= low && frequency <= high
        }

        /// True when the whole channel span fits inside this range.
        func contains(_ span: ClosedRange<Double>) -> Bool {
            span.lowerBound >= low - Self.tolerance && span.upperBound <= high + Self.tolerance
        }
    }

    static func channels(countryCode: String?, band: WiFiBand) -> [RegulatoryChannel] {
        guard let rules = rules(countryCode: countryCode) else { return [] }
        let candidates: [Int]
        switch band {
        case .band24: candidates = Array(1...14)
        case .band5: candidates = Array(stride(from: 36, through: 165, by: 4))
        case .band6: candidates = Array(stride(from: 1, through: 233, by: 4))
        case .unknown: return []
        }
        return candidates.compactMap { channel in
            let frequency: Double
            switch band {
            case .band24: frequency = channel == 14 ? 2484 : 2407 + Double(channel) * 5
            case .band5: frequency = 5000 + Double(channel) * 5
            case .band6: frequency = 5950 + Double(channel) * 5
            case .unknown: return nil
            }
            guard let rule = rules.first(where: { $0.contains(frequency) }) else { return nil }
            return RegulatoryChannel(
                channel: channel,
                isDFS: (band == .band5 && (52...144).contains(channel)) || rule.isDFS
            )
        }
    }

    /// True when the whole channel, at its width, fits an allowed frequency
    /// range of the country. Returns nil when no regulatory data is available
    /// for the country, so a caller can tell "not allowed" from "not known".
    static func allows(
        countryCode: String?, band: WiFiBand, channel: Int, widthMHz: Int
    ) -> Bool? {
        guard let rules = rules(countryCode: countryCode) else { return nil }
        guard let span = channelSpanMHz(band: band, channel: channel, widthMHz: widthMHz)
        else { return nil }
        return rules.contains { $0.contains(span) }
    }

    /// Occupied frequency span of a channel at its width. In 5 GHz a bonded
    /// channel is numbered by its primary 20 MHz channel, so the centre moves
    /// by 2, 6 or 14 channel numbers for 40, 80 and 160 MHz. 6 GHz candidates
    /// already name their centre channel.
    static func channelSpanMHz(
        band: WiFiBand, channel: Int, widthMHz: Int
    ) -> ClosedRange<Double>? {
        guard channel > 0 else { return nil }
        let width = Double(max(20, widthMHz))
        let center: Double
        switch band {
        case .band24:
            center = channel == 14 ? 2484 : 2407 + Double(channel) * 5
        case .band5:
            let offset: Double =
                width >= 160 ? 14 : width >= 80 ? 6 : width >= 40 ? 2 : 0
            center = 5000 + (Double(channel) + offset) * 5
        case .band6:
            center = 5950 + Double(channel) * 5
        case .unknown:
            return nil
        }
        return (center - width / 2)...(center + width / 2)
    }

    /// Rules for a country, falling back to the world domain (`00`). Nil when
    /// the country code is empty or unknown and the database has no fallback.
    static func rules(countryCode: String?) -> [Rule]? {
        guard let countryCode else { return nil }
        let key = countryCode.trimmingCharacters(in: .whitespaces).uppercased()
        guard key.count == 2 else { return nil }
        let rules = database[key] ?? database["00"]
        guard let rules, !rules.isEmpty else { return nil }
        return rules
    }

    static func load(from url: URL) -> [String: [Rule]] {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return [:] }
        return parse(text)
    }

    static func parse(_ text: String) -> [String: [Rule]] {
        var result: [String: [Rule]] = [:]
        var current: String?
        for rawLine in text.split(whereSeparator: \.isNewline) {
            let line = String(rawLine).trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("country ") {
                current = String(line.dropFirst("country ".count).prefix(2)).uppercased()
                if result[current!] == nil { result[current!] = [] }
            } else if let current, line.hasPrefix("(") {
                let parts = line.split(separator: "@", maxSplits: 1)
                guard parts.count == 2 else { continue }
                let range = parts[0].replacingOccurrences(of: "(", with: "")
                    .replacingOccurrences(of: ")", with: "")
                    .trimmingCharacters(in: .whitespaces)
                let bounds = range.split(separator: "-").compactMap {
                    Double($0.trimmingCharacters(in: .whitespaces))
                }
                guard bounds.count == 2 else { continue }
                result[current, default: []].append(
                    Rule(low: bounds[0], high: bounds[1], isDFS: line.contains("DFS"))
                )
            }
        }
        return result
    }
}
