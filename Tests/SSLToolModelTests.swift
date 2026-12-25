import LanFiCore
import XCTest

@MainActor
final class SSLToolModelTests: XCTestCase {
    private struct FakeError: LocalizedError {
        var errorDescription: String? { "handshake failed" }
    }

    private actor StagedInspector: TLSCertificateInspecting {
        private(set) var calls: [(host: String, port: UInt16)] = []
        private var continuations: [CheckedContinuation<TLSCertificateReport, Error>] = []
        private var hold = true

        func setHold(_ value: Bool) { hold = value }

        func inspect(host: String, port: UInt16, timeout: TimeInterval) async throws
            -> TLSCertificateReport
        {
            calls.append((host, port))
            if hold {
                return try await withCheckedThrowingContinuation { continuation in
                    continuations.append(continuation)
                }
            }
            return TLSCertificateReport(
                host: host, port: port, certificates: [], trusted: true, checkedAt: Date())
        }

        func release(host: String, port: UInt16) {
            let pending = continuations
            continuations = []
            for continuation in pending {
                continuation.resume(
                    returning: TLSCertificateReport(
                        host: host, port: port, certificates: [], trusted: true,
                        checkedAt: Date()))
            }
        }

        func fail(_ error: Error) {
            let pending = continuations
            continuations = []
            for continuation in pending {
                continuation.resume(throwing: error)
            }
        }
    }

    private func waitUntil(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<300 {
            if condition() { return }
            await Task.yield()
        }
        XCTFail("Condition not reached")
    }

    func testEmbeddedPortIsUsedAndConflictRequiresConfirmation() async throws {
        try await AnalysisTargetTestSupport.withPreserved {
            let inspector = StagedInspector()
            await inspector.setHold(false)
            let model = SSLToolModel(inspector: inspector)
            model.host = "example.test:8443"
            model.portText = "443"
            model.run()

            XCTAssertEqual(model.portText, "8443")
            XCTAssertNotNil(model.errorMessage)
            XCTAssertFalse(model.isRunning)
            let before = await inspector.calls
            XCTAssertTrue(before.isEmpty)

            model.run()
            await waitUntil { !model.isRunning && model.report != nil }
            let calls = await inspector.calls
            XCTAssertEqual(calls.map(\.host), ["example.test"])
            XCTAssertEqual(calls.map(\.port), [8443])
            XCTAssertEqual(model.report?.host, "example.test")
            XCTAssertEqual(model.report?.port, 8443)
            XCTAssertEqual(AnalysisTarget.shared.history.first, "example.test:8443")
        }
    }

    func testURLInputAndIPv6EndpointAreRememberedNormalized() async throws {
        try await AnalysisTargetTestSupport.withPreserved {
            let inspector = StagedInspector()
            await inspector.setHold(false)
            let model = SSLToolModel(inspector: inspector)
            model.host = "https://example.test:8443/"
            model.portText = "443"
            model.run()
            XCTAssertEqual(model.portText, "8443")
            XCTAssertNotNil(model.errorMessage)

            model.host = "[2001:db8::1]:8443"
            model.portText = "443"
            model.run()
            XCTAssertEqual(model.portText, "8443")
            model.run()
            await waitUntil { !model.isRunning && model.report != nil }
            XCTAssertEqual(model.report?.host, "2001:db8::1")
            XCTAssertEqual(model.report?.port, 8443)
            XCTAssertEqual(AnalysisTarget.shared.history.first, "[2001:db8::1]:8443")
        }
    }

    func testInvalidPortIsNotReplacedWithDefault() async {
        let inspector = StagedInspector()
        await inspector.setHold(false)
        let model = SSLToolModel(inspector: inspector)
        model.host = "example.test"
        for port in ["", "0", "65536", "abc"] {
            model.portText = port
            model.run()
            XCTAssertNotNil(model.errorMessage, "port \(port)")
            XCTAssertFalse(model.isRunning)
        }
        let calls = await inspector.calls
        XCTAssertTrue(calls.isEmpty)
    }

    func testLateResultAfterStopCannotOverwriteNewRun() async {
        let inspector = StagedInspector()
        let model = SSLToolModel(inspector: inspector)
        model.host = "first.test"
        model.portText = "443"
        model.run()
        while await inspector.calls.isEmpty { await Task.yield() }
        model.stop()
        await inspector.setHold(false)
        model.host = "second.test"
        model.run()
        await waitUntil { !model.isRunning && model.report != nil }

        await inspector.release(host: "first.test", port: 443)
        for _ in 0..<30 { await Task.yield() }
        XCTAssertEqual(model.report?.host, "second.test")
        XCTAssertNil(model.errorMessage)
        XCTAssertFalse(model.isRunning)
    }

    func testLateFailureAfterClearDoesNotSetError() async {
        let inspector = StagedInspector()
        let model = SSLToolModel(inspector: inspector)
        model.run()
        while await inspector.calls.isEmpty { await Task.yield() }
        model.clear()
        await inspector.fail(FakeError())
        for _ in 0..<30 { await Task.yield() }
        XCTAssertNil(model.errorMessage)
        XCTAssertNil(model.report)
        XCTAssertFalse(model.isRunning)
    }
}
