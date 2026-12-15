import XCTest
@testable import LanFiCore

/// G37 — workload verdicts are deterministic and refuse to guess without data.
final class WorkloadAssessmentTests: XCTestCase {
    private func verdict(
        _ profile: WorkloadProfile, latency: Double?, jitter: Double? = nil,
        loss: Double? = nil, download: Double?
    ) -> WorkloadVerdict {
        WorkloadAssessor.verdict(
            profile,
            WorkloadInput(
                latencyMilliseconds: latency, jitterMilliseconds: jitter,
                lossPercent: loss, downloadMbps: download))
    }

    func testCleanLinkSuitsEveryProfile() {
        for profile in WorkloadProfile.allCases {
            XCTAssertEqual(
                verdict(profile, latency: 20, jitter: 3, loss: 0, download: 200), .suits,
                "\(profile) should suit a clean link")
        }
    }

    func testVideoCallToleratesWhatGamingDoesNot() {
        // 80 ms is fine for a call and only marginal for gaming.
        XCTAssertEqual(verdict(.videoCall, latency: 80, download: 50), .suits)
        XCTAssertEqual(verdict(.gaming, latency: 80, download: 50), .marginal)
    }

    func testHighJitterDegradesGaming() {
        XCTAssertEqual(verdict(.gaming, latency: 20, jitter: 40, download: 100), .poor)
    }

    func testStreamingNeedsBandwidth() {
        XCTAssertEqual(verdict(.streaming, latency: 80, download: 12), .marginal)
        XCTAssertEqual(verdict(.streaming, latency: 80, download: 4), .poor)
    }

    func testMissingInputsAreInsufficientNotGreen() {
        for profile in WorkloadProfile.allCases {
            XCTAssertEqual(verdict(profile, latency: nil, download: 100), .insufficient)
            XCTAssertEqual(verdict(profile, latency: 20, download: nil), .insufficient)
        }
    }

    func testEveryProfileReportsAResult() {
        let results = WorkloadAssessor.assess(
            WorkloadInput(
                latencyMilliseconds: 20, jitterMilliseconds: nil, lossPercent: nil,
                downloadMbps: 100))
        XCTAssertEqual(results.map(\.profile), WorkloadProfile.allCases)
        XCTAssertEqual(Set(results.map(\.verdict)), [.suits])
    }
}
