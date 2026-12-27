import XCTest
import LanFiCore

final class SSLPresentationTests: XCTestCase {
    private let checked = Date(timeIntervalSince1970: 1_700_000_000)

    private func certificate(
        subject: String = "example.com",
        issuer: String = "Example CA",
        notBefore: Date? = Date(timeIntervalSince1970: 1_600_000_000),
        notAfter: Date? = Date(timeIntervalSince1970: 1_900_000_000)
    ) -> TLSCertificate {
        TLSCertificate(
            subject: subject, issuer: issuer, notBefore: notBefore, notAfter: notAfter)
    }

    private func report(
        host: String = "example.com", port: UInt16 = 443,
        certificates: [TLSCertificate]? = nil, trusted: Bool = true,
        failure: TLSCertificateFailure? = nil
    ) -> TLSCertificateReport {
        TLSCertificateReport(
            host: host, port: port,
            certificates: certificates ?? [certificate()],
            trusted: trusted, checkedAt: checked, failure: failure)
    }

    func testActualEndpointNamesTheCheckedHostAndIPv6Port() {
        let v4 = SSLReportPresentation(report: report(host: "example.com", port: 8443))
        XCTAssertEqual(v4.endpoint, "example.com:8443")
        let v6 = SSLReportPresentation(report: report(host: "2001:db8::1", port: 8443))
        XCTAssertEqual(v6.endpoint, "[2001:db8::1]:8443")
        XCTAssertEqual(v6.report.checkedAt, checked)
        XCTAssertFalse(v6.trustSource.isEmpty)
    }

    func testExpiredLeafIsNamedEvenWhenTrustSaysTrue() {
        let expired = certificate(
            notAfter: Date(timeIntervalSince1970: 1_699_000_000))
        let presentation = SSLReportPresentation(report: report(certificates: [expired]))
        guard case .expired(let daysAgo) = presentation.diagnosis else {
            return XCTFail("expected expired diagnosis, got \(presentation.diagnosis)")
        }
        XCTAssertGreaterThan(daysAgo, 0)
        XCTAssertEqual(presentation.statusTone, .bad)
    }

    func testNotYetValidLeafIsDistinctFromExpired() {
        let future = certificate(
            notBefore: Date(timeIntervalSince1970: 1_700_100_000),
            notAfter: Date(timeIntervalSince1970: 1_900_000_000))
        let presentation = SSLReportPresentation(report: report(certificates: [future]))
        XCTAssertEqual(presentation.diagnosis, .notYetValid)
        XCTAssertEqual(presentation.statusText, "Not yet valid")
        XCTAssertEqual(presentation.statusTone, .bad)
    }

    func testTrustedLeafDoesNotHideHostnameMismatchOrChainFailure() {
        let mismatch = SSLReportPresentation(
            report: report(trusted: false, failure: .hostnameMismatch))
        XCTAssertEqual(mismatch.diagnosis, .hostnameMismatch)
        XCTAssertEqual(mismatch.statusTone, .bad)

        let untrusted = SSLReportPresentation(report: report(trusted: false))
        XCTAssertEqual(untrusted.diagnosis, .untrustedChain)
        XCTAssertEqual(untrusted.statusText, "Untrusted")

        let missing = SSLReportPresentation(report: report(certificates: [], trusted: false))
        XCTAssertEqual(missing.diagnosis, .missingCertificate)
        XCTAssertEqual(missing.statusTone, .bad)
    }

    func testTrustedChainExpiringSoonWarnsWithoutHidingTrust() {
        let soon = certificate(
            notAfter: checked.addingTimeInterval(10 * 86_400))
        let presentation = SSLReportPresentation(report: report(certificates: [soon]))
        XCTAssertEqual(presentation.diagnosis, .trusted)
        XCTAssertEqual(presentation.statusTone, .warning)
        XCTAssertEqual(presentation.statusText, "Trusted · expires soon")
    }

    func testUnknownIssuerIsCalledOutWhileTrusted() {
        let presentation = SSLReportPresentation(
            report: report(certificates: [certificate(issuer: "Unknown")]))
        XCTAssertTrue(presentation.hasUnknownIssuer)
        XCTAssertEqual(presentation.statusText, "Trusted · issuer unknown")
        XCTAssertEqual(presentation.statusTone, .warning)
    }

    func testChainIsOrderedLeafIntermediateRoot() {
        let rows = SSLReportPresentation(
            report: report(certificates: [
                certificate(subject: "leaf"), certificate(subject: "intermediate"),
                certificate(subject: "root"),
            ])
        ).rows
        XCTAssertEqual(rows.map(\.certificate.subject), ["leaf", "intermediate", "root"])
        XCTAssertEqual(rows.map(\.role), [.leaf, .intermediate, .root])
    }

    func testCopyKeepsLongSubjectAndIssuerWithDiagnosisAndCheckDate() {
        let longSubject = String(repeating: "very-long-subject-name.example ", count: 8)
        let longIssuer = String(repeating: "Very Long Intermediate CA Name ", count: 8)
        let presentation = SSLReportPresentation(
            report: report(certificates: [
                certificate(subject: longSubject, issuer: longIssuer),
                certificate(subject: "Root CA", issuer: "Root CA"),
            ]))
        let document = SSLCopy.document(for: presentation)

        XCTAssertEqual(document.lineCount, 9)
        XCTAssertTrue(document.text.contains(longSubject))
        XCTAssertTrue(document.text.contains(longIssuer))
        XCTAssertTrue(document.text.contains("LanFi TLS example.com:443"))
        XCTAssertTrue(document.text.contains("Trust source:"))
        XCTAssertTrue(document.text.contains("Checked: 2023-11-14T22:13:20Z"))
        XCTAssertTrue(document.text.contains(SSLCertificateRole.leaf.label))
        XCTAssertTrue(document.text.contains(SSLCertificateRole.root.label))
        XCTAssertEqual(presentation.longCertificateRows.count, 1)
    }

    func testFailureClassificationSeparatesTimeoutFromTransport() {
        XCTAssertEqual(SSLFailurePresentation.classify(TLSCertificateError.timedOut), .timedOut)
        XCTAssertEqual(
            SSLFailurePresentation.classify(URLError(.timedOut)), .timedOut)
        guard
            case .transport(let message) = SSLFailurePresentation.classify(
                URLError(.cannotConnectToHost))
        else {
            return XCTFail("expected transport classification")
        }
        XCTAssertFalse(message.isEmpty)
    }
}

@MainActor
final class SSLFailureModelTests: XCTestCase {
    private actor FailingInspector: TLSCertificateInspecting {
        let error: Error
        init(error: Error) { self.error = error }

        func inspect(host: String, port: UInt16, timeout: TimeInterval) async throws
            -> TLSCertificateReport
        {
            throw error
        }
    }

    private func waitUntil(_ condition: @MainActor () -> Bool) async {
        for _ in 0..<300 {
            if condition() { return }
            await Task.yield()
        }
        XCTFail("Condition not reached")
    }

    func testTimeoutAndTransportFailureHaveDifferentStatus() async {
        let timedOut = SSLToolModel(inspector: FailingInspector(error: TLSCertificateError.timedOut))
        timedOut.host = "example.test"
        timedOut.run()
        await waitUntil { !timedOut.isRunning && timedOut.errorMessage != nil }
        XCTAssertEqual(timedOut.failureKind, .timedOut)
        XCTAssertNil(timedOut.report)

        let refused = SSLToolModel(
            inspector: FailingInspector(error: URLError(.cannotConnectToHost)))
        refused.host = "example.test"
        refused.run()
        await waitUntil { !refused.isRunning && refused.errorMessage != nil }
        guard case .transport = refused.failureKind else {
            return XCTFail("expected transport failure")
        }
        refused.clear()
        XCTAssertNil(refused.failureKind)
        XCTAssertNil(refused.errorMessage)
    }
}
