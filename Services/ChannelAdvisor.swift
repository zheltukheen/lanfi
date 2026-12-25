import Foundation

enum ChannelAdvisor {
    static func advice(
        for network: NetworkModel, report: AnalysisReport, allNetworks: [NetworkModel]
    ) -> ChannelAdvice? {
        guard network.band != .unknown else { return nil }
        let country = network.countryCode ?? NetworkAnalyzer.countryCode(in: allNetworks)
        // Score the complete candidate set first; generation, region and plan
        // filters must never lose a valid candidate behind a small top-N cut.
        let candidates = NetworkAnalyzer.recommendations(
            for: network.band, among: allNetworks, countryCode: country, limit: Int.max
        )
        guard !candidates.isEmpty else { return nil }

        let current = candidates.first { $0.channel == network.channel && $0.widthMHz == network.channelWidthMHz }
        let currentIsDFS = network.isDFSChannel
        let model = network.routerModel
        let rulesAvailable = RegulatoryDatabase.rules(countryCode: country) != nil
        var basis =
            rulesAvailable
            ? String(localized: "Regional rules applied")
            : String(localized: "Regional rules unknown")
        let preliminary = !rulesAvailable || current == nil

        var compatible = candidates.filter { supports($0, generation: network.generation) }
        guard !compatible.isEmpty else { return nil }

        // Local regulation decides first: a channel the country does not allow
        // is never suggested, even when an AP or controller advertises it.
        if rulesAvailable {
            compatible = compatible.filter {
                RegulatoryDatabase.allows(
                    countryCode: country, band: network.band,
                    channel: $0.channel, widthMHz: $0.widthMHz) ?? false
            }
            guard !compatible.isEmpty else {
                return unavailable(
                    network: network, country: country, basis: basis, preliminary: preliminary,
                    reason: String(localized: "Regional rules allow no candidate channel for this router."),
                    routerModel: model)
            }
        }

        // Controller and Country IE plans are strict when present; an empty
        // intersection means the plan cannot be satisfied, not that it is ignored.
        let controllerChannels = ChannelPlanCache.channels(for: network.bssid)
        if !controllerChannels.isEmpty {
            let allowed = Set(controllerChannels)
            let filtered = compatible.filter { allowed.contains($0.channel) }
            guard !filtered.isEmpty else {
                return unavailable(
                    network: network, country: country, basis: basis, preliminary: preliminary,
                    reason: String(localized: "The controller channel plan has no channel allowed for this router."),
                    routerModel: model)
            }
            compatible = filtered
            basis = String(localized: "Controller channel plan applied")
        } else {
            let countryChannels = network.countryIEChannels
            if !countryChannels.isEmpty {
                let filtered = compatible.filter { countryChannels.contains($0.channel) }
                guard !filtered.isEmpty else {
                    return unavailable(
                        network: network, country: country, basis: basis, preliminary: preliminary,
                        reason: String(
                            localized: "The access point country IE lists no channel allowed for this router."),
                        routerModel: model)
                }
                compatible = filtered
                basis = String(localized: "AP Country IE channels applied")
            }
        }

        // If the router is already on a non-DFS channel, do not suggest a DFS
        // channel: many routers/regions block it and the user would lose the AP.
        let nonDFS = compatible.filter { !$0.isDFS }
        let pool: [ChannelRecommendation]
        if !currentIsDFS, !nonDFS.isEmpty {
            pool = nonDFS
        } else {
            pool = compatible
        }
        guard let recommended = pool.first else {
            return unavailable(
                network: network, country: country, basis: basis, preliminary: preliminary,
                reason: String(localized: "No supported channel is available for this router."),
                routerModel: model)
        }

        let currentScore = current?.score
        let threshold = 10
        let shouldChange: Bool
        let isBelowThreshold: Bool
        let reason: String
        if current == nil {
            // Without a score for the current channel/width, do not compute a
            // gain from zero or promise an improvement.
            shouldChange = false
            isBelowThreshold = false
            reason = String(
                localized:
                    "Current channel width could not be scored; the recommendation is preliminary.")
        } else {
            let improvement = recommended.score - (currentScore ?? 0)
            shouldChange = improvement >= threshold
            isBelowThreshold = !shouldChange && improvement > 0
            if isBelowThreshold {
                reason = String(
                    format: String(
                        localized:
                            "Another channel scores %lld points higher, below the %lld-point change threshold."
                    ),
                    improvement, threshold)
            } else if !shouldChange {
                reason = String(localized: "Current channel is already the best available for this router and band.")
            } else if currentIsDFS {
                reason = String(localized: "Current DFS channel is busy; recommended a less loaded supported channel.")
            } else if recommended.isDFS {
                reason = String(localized: "Only DFS channels are less loaded; confirm the router/region allows DFS.")
            } else {
                reason = String(
                    format: String(localized: "Less loaded channel for %@; DFS candidates were avoided."),
                    network.band.label)
            }
        }
        return ChannelAdvice(
            currentChannel: network.channel,
            currentWidthMHz: network.channelWidthMHz,
            currentScore: currentScore,
            recommendation: recommended,
            shouldChange: shouldChange,
            reason: reason,
            routerModel: model,
            generation: network.generation,
            regionCode: country,
            basis: basis,
            isBelowThreshold: isBelowThreshold,
            isPreliminary: preliminary
        )
    }

    private static func unavailable(
        network: NetworkModel,
        country: String?,
        basis: String,
        preliminary: Bool,
        reason: String,
        routerModel: String?
    ) -> ChannelAdvice {
        ChannelAdvice(
            currentChannel: network.channel,
            currentWidthMHz: network.channelWidthMHz,
            currentScore: nil,
            recommendation: nil,
            shouldChange: false,
            reason: reason,
            routerModel: routerModel,
            generation: network.generation,
            regionCode: country,
            basis: basis,
            isBelowThreshold: false,
            isPreliminary: preliminary
        )
    }

    private static func supports(_ recommendation: ChannelRecommendation, generation: WiFiStandard) -> Bool {
        switch recommendation.band {
        case .band6:
            // 6 GHz requires Wi-Fi 6E/7 (11ax or 11be).
            return generation == .mode11ax || generation == .mode11be
        case .band5:
            // 11b/g are 2.4 GHz-only; 11n/ac/ax/be may use 5 GHz.
            return generation != .mode11b && generation != .mode11g
        case .band24:
            return true
        case .unknown:
            return false
        }
    }
}
