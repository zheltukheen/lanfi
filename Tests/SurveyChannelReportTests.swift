import PDFKit
import XCTest

final class SurveyChannelReportTests: XCTestCase {
    private func sample(
        channel: Int?, band: WiFiBand? = .band5, rssi: Int, x: Double = 0.5
    ) -> SurveySample {
        SurveySample(
            id: UUID(), x: x, y: x, rssi: rssi, ssid: "Lab", bssid: "AA:00:00:00:00:01",
            recordedAt: Date(), band: band, channel: channel)
    }

    private func project(samples: [SurveySample], requirement: SurveyRequirement? = nil)
        -> SurveyProject
    {
        var project = SurveyProject.new(name: "HQ")
        project.samples = samples
        if let requirement { project.requirement = requirement }
        return project
    }

    func testGroupsByBandAndChannel() throws {
        let project = project(samples: [
            sample(channel: 36, rssi: -50),
            sample(channel: 36, rssi: -60),
            sample(channel: 149, rssi: -70),
            sample(channel: 6, band: .band24, rssi: -40),
        ])
        let summaries = SurveyChannelReport.summaries(project: project)
        XCTAssertEqual(summaries.count, 3)
        // 2.4 GHz sorts before 5 GHz, then by channel number.
        XCTAssertEqual(summaries.map(\.channel), [6, 36, 149])
        let channel36 = try XCTUnwrap(summaries.first { $0.channel == 36 })
        XCTAssertEqual(channel36.sampleCount, 2)
        XCTAssertEqual(channel36.averageRSSI, -55)
        XCTAssertEqual(channel36.weakestRSSI, -60)
        XCTAssertEqual(channel36.band, WiFiBand.band5)
    }

    func testPointsWithoutAChannelAreCountedSeparately() {
        let project = project(samples: [
            sample(channel: 36, rssi: -50),
            sample(channel: nil, rssi: -55),
            sample(channel: nil, rssi: -60),
        ])
        XCTAssertEqual(SurveyChannelReport.summaries(project: project).count, 1)
        XCTAssertEqual(SurveyChannelReport.unrecordedCount(project: project), 2)
    }

    func testFailingCountNeedsAnEnabledRequirement() {
        let samples = [
            sample(channel: 36, rssi: -50),
            sample(channel: 36, rssi: -80),
        ]
        let off = SurveyChannelReport.summaries(project: project(samples: samples))
        XCTAssertEqual(off.first?.failingCount, 0, "a disabled requirement judges nothing")

        let on = SurveyChannelReport.summaries(
            project: project(
                samples: samples, requirement: SurveyRequirement(isEnabled: true, minRSSI: -67)))
        XCTAssertEqual(on.first?.failingCount, 1)
        XCTAssertEqual(on.first?.detail.contains("1"), true)
    }

    func testReportPageFollowsThePlan() {
        let project = project(samples: [
            sample(channel: 36, rssi: -50),
            sample(channel: 44, rssi: -62),
        ])
        let data = SurveyReportExporter.makeChannelReportPDF(
            project: project, image: nil, networkName: "Lab")
        let document = PDFDocument(data: data)
        XCTAssertEqual(document?.pageCount, 2, "the plan page plus one channel page")
    }
}
