import XCTest
import LanFiCore

final class NetworkAnalyzerTests: XCTestCase {
    override func setUpWithError() throws {
        RegulatoryDatabase.database = RegulatoryDatabase.load(from: try Self.regulatoryDatabaseURL())
    }

    private static func regulatoryDatabaseURL() throws -> URL {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("Resources/regulatory-db.txt")
        guard FileManager.default.fileExists(atPath: url.path) else {
            throw XCTSkip("regulatory-db.txt is not in the source tree")
        }
        return url
    }

    func testChannelChartSeparatesBandsAndSkipsMissingChannels() {
        let groups = SupportedChannel.groups(in: [
            makeNetwork(band: .band24, channel: 1), makeNetwork(band: .band6, channel: 1),
            makeNetwork(band: .band6, channel: 1), makeNetwork(band: .unknown, channel: 0),
        ])
        XCTAssertEqual(groups.count, 2)
        XCTAssertEqual(groups[SupportedChannel(band: .band24, channel: 1)]?.count, 1)
        XCTAssertEqual(groups[SupportedChannel(band: .band6, channel: 1)]?.count, 2)
    }

    // MARK: - Scoring

    func testSignalScoreIsMonotonicAndBounded() {
        let values = stride(from: -100, through: -30, by: 5).map(NetworkAnalyzer.signalScore)
        XCTAssertEqual(values.first, 0, "Very weak signals should score 0")
        XCTAssertEqual(values.last, 100, "Very strong signals should score 100")
        for pair in zip(values, values.dropFirst()) {
            XCTAssertLessThanOrEqual(pair.0, pair.1, "Signal score must not decrease as RSSI improves")
        }
    }

    func testSNRScoreUsesUsefulRange() {
        XCTAssertEqual(NetworkAnalyzer.snrScore(snr: 0), 0)
        XCTAssertEqual(NetworkAnalyzer.snrScore(snr: 40), 100)
        XCTAssertGreaterThan(NetworkAnalyzer.snrScore(snr: 25), NetworkAnalyzer.snrScore(snr: 15))
    }

    func testSecurityScoreRanksModernSecurityHigher() {
        let open = makeNetwork(security: "Open")
        let wep = makeNetwork(security: "WEP")
        let wpa = makeNetwork(security: "WPA Personal")
        let wpa2 = makeNetwork(security: "WPA2 Personal")
        let wpa3 = makeNetwork(security: "WPA3 Personal")

        XCTAssertLessThan(NetworkAnalyzer.securityScore(for: open), NetworkAnalyzer.securityScore(for: wep))
        XCTAssertLessThan(NetworkAnalyzer.securityScore(for: wep), NetworkAnalyzer.securityScore(for: wpa))
        XCTAssertLessThan(NetworkAnalyzer.securityScore(for: wpa), NetworkAnalyzer.securityScore(for: wpa2))
        XCTAssertLessThan(NetworkAnalyzer.securityScore(for: wpa2), NetworkAnalyzer.securityScore(for: wpa3))
    }

    func testWPSAndPMFAffectSecurityScore() {
        let hardened = makeNetwork(security: "WPA3 Personal", wpsEnabled: false, pmfRequired: true)
        let weakened = makeNetwork(security: "WPA2 Personal", wpsEnabled: true, pmfRequired: false)
        XCTAssertGreaterThan(NetworkAnalyzer.securityScore(for: hardened), NetworkAnalyzer.securityScore(for: weakened))
    }

    func testQualityScoreStaysInRangeForExtremes() {
        let strong = makeNetwork(signal: -30, noise: -95, snr: 65, utilization: 0)
        let weak = makeNetwork(signal: -97, noise: -80, snr: 2, utilization: 100)
        let strongReport = NetworkAnalyzer.analyze(networks: [strong])
        let weakReport = NetworkAnalyzer.analyze(networks: [weak])

        XCTAssertTrue((0...100).contains(strongReport.metricsByNetworkId[strong.id]!.qualityScore))
        XCTAssertTrue((0...100).contains(weakReport.metricsByNetworkId[weak.id]!.qualityScore))
        XCTAssertGreaterThan(
            strongReport.metricsByNetworkId[strong.id]!.qualityScore,
            weakReport.metricsByNetworkId[weak.id]!.qualityScore
        )
    }

    // MARK: - Overlap

    func testTwentyMHzChannelsOverlapByFrequencyDistance() {
        let channel1 = makeNetwork(band: .band24, channel: 1, width: 20)
        let channel2 = makeNetwork(band: .band24, channel: 2, width: 20)
        let channel6 = makeNetwork(band: .band24, channel: 6, width: 20)

        XCTAssertEqual(NetworkAnalyzer.overlapFraction(channel1, channel2), 0.75, accuracy: 0.001)
        XCTAssertEqual(NetworkAnalyzer.overlapFraction(channel1, channel6), 0.0, accuracy: 0.001)
    }

    func testDifferentBandsNeverOverlap() {
        let ghz24 = makeNetwork(band: .band24, channel: 1, width: 20)
        let ghz5 = makeNetwork(band: .band5, channel: 36, width: 80)
        XCTAssertEqual(NetworkAnalyzer.overlapFraction(ghz24, ghz5), 0)
    }

    func testWideChannelOverlapsNarrowNeighbours() {
        let wide = makeNetwork(band: .band5, channel: 36, width: 80)
        let narrow = makeNetwork(band: .band5, channel: 40, width: 20)
        XCTAssertGreaterThan(NetworkAnalyzer.overlapFraction(wide, narrow), 0.2)
    }

    func testCongestionGrowsWithNeighbours() {
        let target = makeNetwork(id: "target", channel: 6)
        let neighbour = makeNetwork(id: "neighbour", channel: 6, signal: -50)
        let lone = NetworkAnalyzer.metricsFor(target, among: [target])
        let crowded = NetworkAnalyzer.metricsFor(target, among: [target, neighbour])

        XCTAssertGreaterThan(crowded.interferenceLoad, lone.interferenceLoad)
        XCTAssertLessThan(crowded.congestionScore, lone.congestionScore)
        XCTAssertEqual(crowded.coChannelCount, 1)
        XCTAssertTrue(crowded.issues.contains { $0.title == "Congested channel" })
    }

    func testReportedUtilizationIsNotAddedTwice() {
        // The AP's own BSS Load already contains the neighbour's airtime, so a
        // 60 % reading plus one overlapping neighbour must stay at 60 %.
        let target = makeNetwork(id: "target", channel: 6, utilization: 60)
        let neighbour = makeNetwork(id: "neighbour", channel: 6, signal: -80)
        let lonely = NetworkAnalyzer.metricsFor(target, among: [target])
        let crowded = NetworkAnalyzer.metricsFor(target, among: [target, neighbour])

        XCTAssertEqual(lonely.interferenceLoad, 0.6, accuracy: 0.0001)
        XCTAssertEqual(crowded.interferenceLoad, 0.6, accuracy: 0.0001)
        XCTAssertEqual(crowded.congestionScore, lonely.congestionScore)
    }

    func testNeighbourLoadAboveTheReportedUtilizationWins() {
        let target = makeNetwork(id: "target", channel: 6, utilization: 10)
        let neighbour = makeNetwork(id: "neighbour", channel: 6, signal: -40)
        let crowded = NetworkAnalyzer.metricsFor(target, among: [target, neighbour])

        XCTAssertGreaterThan(crowded.interferenceLoad, 0.1)
    }

    // MARK: - Recommendations

    func testRecommendationAvoidsOccupiedChannels() {
        let occupied1 = makeNetwork(id: "a", channel: 1, signal: -45)
        let occupied11 = makeNetwork(id: "b", channel: 11, signal: -45)
        let recommendations = NetworkAnalyzer.recommendations(
            for: .band24,
            among: [occupied1, occupied11]
        )

        XCTAssertEqual(recommendations.first?.channel, 6)
        XCTAssertGreaterThan(recommendations.first?.score ?? 0, 60)
    }

    func testRecommendationFindsQuietFiveGHzChannel() {
        var networks = (36...48).map { channel in
            makeNetwork(id: "busy-\(channel)", band: .band5, channel: channel, width: 20, signal: -40)
        }
        networks.append(makeNetwork(id: "quiet", band: .band5, channel: 149, width: 20, signal: -70))

        let recommendations = NetworkAnalyzer.recommendations(for: .band5, among: networks)
        XCTAssertFalse(recommendations.isEmpty)
        XCTAssertNotEqual(recommendations.first?.channel, 36)
    }

    func testEmptyBandIsScoredAsClear() {
        let recommendations = NetworkAnalyzer.recommendations(for: .band5, among: [])
        XCTAssertEqual(recommendations.first?.score, 100)
    }

    func testWiFi7GenerationIsRecognised() {
        XCTAssertEqual(WiFiStandard.mode11be.label, "11be")
        XCTAssertGreaterThan(WiFiStandard.mode11be.sortOrder, WiFiStandard.mode11ax.sortOrder)
    }

    func testAnalysisIsDeterministic() {
        let networks = [
            makeNetwork(id: "a", channel: 1, signal: -55),
            makeNetwork(id: "b", channel: 6, signal: -70),
        ]
        let first = NetworkAnalyzer.analyze(networks: networks)
        let second = NetworkAnalyzer.analyze(networks: networks)
        XCTAssertEqual(first.averageQuality, second.averageQuality)
        XCTAssertEqual(first.recommendationsByBand[.band24], second.recommendationsByBand[.band24])
    }

    // MARK: - Security findings

    func testOpenNetworkAndWPSBecomeFindings() {
        let open = makeNetwork(ssid: "Cafe", security: "Open", wpsEnabled: true)
        let report = NetworkAnalyzer.analyze(networks: [open])

        XCTAssertTrue(report.securityFindings.contains { $0.title == "Open network" && $0.severity == .critical })
        XCTAssertTrue(report.securityFindings.contains { $0.title == "WPS enabled" })
        XCTAssertEqual(report.criticalFindingCount, 1)
    }

    func testSecureNetworkHasNoCriticalFindings() {
        let secure = makeNetwork(security: "WPA3 Personal", pmfRequired: true)
        let report = NetworkAnalyzer.analyze(networks: [secure])
        XCTAssertEqual(report.criticalFindingCount, 0)
    }

    func testDFSChannelIsLabelled() {
        let recommendations = NetworkAnalyzer.recommendations(
            for: .band5,
            among: [makeNetwork(band: .band5, channel: 100, signal: -45)],
            limit: 100
        )
        XCTAssertTrue(recommendations.contains { $0.isDFS && $0.channel >= 52 && $0.channel <= 144 })
    }

    func testRussiaExcludesProhibitedUNII2ExtendedChannels() {
        let networks = [makeNetwork(band: .band5, channel: 36, countryCode: "RU")]
        let recommendations = NetworkAnalyzer.recommendations(
            for: .band5, among: networks, countryCode: "RU", limit: 100
        )
        XCTAssertFalse(recommendations.isEmpty)
        XCTAssertFalse(recommendations.contains { (100...128).contains($0.channel) })
        XCTAssertTrue(recommendations.contains { $0.channel == 36 })
    }

    func testAnalysisUsesTheScanCountryForRecommendations() {
        let networks = [
            makeNetwork(id: "ru", band: .band5, channel: 36, countryCode: "RU"),
            makeNetwork(id: "ru-2", band: .band24, channel: 6, countryCode: "RU"),
        ]
        let report = NetworkAnalyzer.analyze(networks: networks)
        let channels = report.recommendations(for: .band5).map(\.channel)
        XCTAssertFalse(channels.isEmpty)
        XCTAssertFalse(channels.contains { (100...128).contains($0) })
    }

    func testRegulatoryFilterChecksTheWholeChannelWidth() throws {
        // 80 MHz at channel 100 spans 5490-5570 MHz, outside the RU ranges.
        XCTAssertFalse(
            try XCTUnwrap(
                RegulatoryDatabase.allows(countryCode: "RU", band: .band5, channel: 100, widthMHz: 80)))
        // 80 MHz at channel 132 spans 5650-5730 MHz, inside 5650-5850 MHz.
        XCTAssertTrue(
            try XCTUnwrap(
                RegulatoryDatabase.allows(countryCode: "RU", band: .band5, channel: 132, widthMHz: 80)))
        // 20 MHz at channel 36 spans 5170-5190 MHz, inside 5150-5350 MHz.
        XCTAssertTrue(
            try XCTUnwrap(
                RegulatoryDatabase.allows(countryCode: "RU", band: .band5, channel: 36, widthMHz: 20)))
    }

    func testRegulatoryDatabaseParsesFractionalBounds() throws {
        let url = try Self.regulatoryDatabaseURL()
        let database = RegulatoryDatabase.load(from: url)
        let rules = try XCTUnwrap(database["RU"])
        XCTAssertTrue(rules.contains { $0.low == 2400 && $0.high == 2483.5 })
    }

    func testDFSRanksAfterNonDFSChannels() {
        let networks = [
            makeNetwork(id: "ap", band: .band5, channel: 36, width: 20, signal: -70, countryCode: "US")
        ]
        let recommendations = NetworkAnalyzer.recommendations(
            for: .band5, among: networks, countryCode: "US", limit: 100
        )
        let firstNonDFS = recommendations.firstIndex { !$0.isDFS }
        let firstDFS = recommendations.firstIndex { $0.isDFS }
        XCTAssertNotNil(firstNonDFS)
        XCTAssertNotNil(firstDFS)
        if let firstNonDFS, let firstDFS {
            XCTAssertLessThan(firstNonDFS, firstDFS)
        }
    }

    func testDFSLeadsOnlyWhenNonDFSIsUnusable() {
        let busy = [36, 40, 44, 48, 149, 153, 157, 161, 165].map { channel in
            makeNetwork(
                id: "busy-\(channel)", band: .band5, channel: channel, width: 20,
                generation: .mode11ac, signal: -30, countryCode: "US")
        }
        let quietDFS = makeNetwork(
            id: "dfs", band: .band5, channel: 100, width: 20,
            generation: .mode11ac, signal: -90, countryCode: "US")
        let recommendations = NetworkAnalyzer.recommendations(
            for: .band5, among: busy + [quietDFS], countryCode: "US", limit: 100
        )
        XCTAssertEqual(recommendations.first?.isDFS, true)
    }
    // MARK: - Spectrum accessibility points

    func testChannelStrongestPointsKeepTheStrongestPerChannel() {
        let weak = makeNetwork(id: "weak", ssid: "Weak", channel: 6, signal: -85)
        let strong = makeNetwork(id: "strong", ssid: "Strong", channel: 6, signal: -55)
        let other = makeNetwork(id: "other", ssid: "Other", channel: 11, signal: -70)

        let points = [weak, other, strong].channelStrongestPoints
        XCTAssertEqual(points.map(\.id), ["strong", "other"])
    }

    func testChannelStrongestPointsOrderByFrequency() {
        let five = makeNetwork(id: "five", band: .band5, channel: 36, signal: -50)
        let two = makeNetwork(id: "two", band: .band24, channel: 6, signal: -50)
        let six = makeNetwork(id: "six", band: .band6, channel: 33, signal: -50)

        let points = [six, two, five].channelStrongestPoints
        XCTAssertEqual(points.map(\.id), ["two", "five", "six"])
    }

    func testSpectrumFrequencyPrefersMeasuredCenter() {
        let measured = makeNetwork(channel: 6, centerFrequency: 2437)
        XCTAssertEqual(measured.spectrumFrequencyMHz, 2437, accuracy: 0.001)
    }

    func testSpectrumFrequencyIsDerivedFromChannelWhenUnmeasured() {
        let channelSix = makeNetwork(channel: 6)
        XCTAssertEqual(channelSix.spectrumFrequencyMHz, 2432, accuracy: 0.001)
    }

    func testOccupancyAccessibilityPointsSortByChannel() {
        let rows = [
            ChannelOccupancy(band: .band24, channel: 11, networkCount: 2, strongestRSSI: -60, averageRSSI: -70),
            ChannelOccupancy(band: .band24, channel: 1, networkCount: 1, strongestRSSI: -70, averageRSSI: -70),
            ChannelOccupancy(band: .band24, channel: 6, networkCount: 3, strongestRSSI: -50, averageRSSI: -60),
        ]
        XCTAssertEqual(rows.accessibilityPoints().map(\.channel), [1, 6, 11])
        XCTAssertEqual(rows.accessibilityPoints().map(\.networkCount), [1, 3, 2])
    }
    func testScoringSpanMatchesRegulatoryGeometry() throws {
        for (band, channel, width) in [
            (WiFiBand.band5, 36, 80), (WiFiBand.band5, 36, 20),
            (WiFiBand.band5, 149, 40), (WiFiBand.band6, 37, 80),
            (WiFiBand.band24, 1, 40),
        ] {
            let scoring = try XCTUnwrap(
                NetworkAnalyzer.spanMHz(band: band, channel: channel, widthMHz: width))
            let regulatory = try XCTUnwrap(
                RegulatoryDatabase.channelSpanMHz(
                    band: band, channel: channel, widthMHz: width))
            XCTAssertEqual(scoring, regulatory)
        }
    }

}

// MARK: - Fixtures

func makeNetwork(
    id: String = UUID().uuidString,
    bssid: String = "AA:BB:CC:DD:EE:FF",
    ssid: String = "Test Network",
    apName: String? = nil,
    band: WiFiBand = .band24,
    channel: Int = 6,
    width: Int = 20,
    generation: WiFiStandard = .mode11ax,
    security: String = "WPA2 Personal",
    vendor: String = "Test Vendor",
    signal: Int = -60,
    noise: Int? = -95,
    snr: Int? = 35,
    utilization: Int? = nil,
    centerFrequency: Int? = nil,
    clients: Int? = nil,
    stations: Int? = nil,
    fastTransition: Bool? = false,
    wpsEnabled: Bool? = false,
    pmfRequired: Bool? = true,
    countryCode: String? = "US",
    informationElements: [InformationElement] = [],
    basicRates: [Double]? = [6, 12, 24]
) -> NetworkModel {
    NetworkModel(
        id: id,
        bssid: bssid,
        ssid: ssid,
        band: band,
        channel: channel,
        channelWidthMHz: width,
        generation: generation,
        security: security,
        vendor: vendor,
        apName: apName,
        mode: "Infrastructure",
        signal: signal,
        noise: noise,
        snr: snr,
        basicRates: basicRates,
        minBasicRate: 6,
        maxBasicRate: 24,
        minRate: 6,
        maxRate: 1200,
        centerFrequency: centerFrequency,
        channelUtilization: utilization,
        beaconInterval: 100,
        beaconRate: 24,
        beaconAirtime: 1,
        beaconMode: "Infrastructure",
        countryCode: countryCode,
        fastTransition: fastTransition,
        protectionMode: "No protection mode",
        stations: stations,
        clients: clients,
        streams: 2,
        type: "Infrastructure",
        wps: wpsEnabled == true ? "Wi-Fi Protected Setup (WPS)" : "Unknown",
        wpsEnabled: wpsEnabled,
        pmfRequired: pmfRequired,
        ieCount: 10,
        ieTotalLength: 100,
        ratesEstimated: true,
        informationElements: informationElements,
        count: 1,
        firstSeen: Date(timeIntervalSince1970: 0),
        lastSeen: Date(timeIntervalSince1970: 0)
    )

}
