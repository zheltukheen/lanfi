import XCTest
import LanFiCore

final class WiFiCallingPresentationTests: XCTestCase {
    private func result(
        host: String, status: WiFiCallingDNSStatus
    ) -> WiFiCallingDNSResult {
        switch status {
        case .resolved:
            return WiFiCallingDNSResult(
                host: host, addresses: ["203.0.113.1"], elapsedMilliseconds: 5, error: nil,
                status: .resolved)
        case .empty:
            return WiFiCallingDNSResult(
                host: host, addresses: [], elapsedMilliseconds: 7, error: nil, status: .empty)
        case .timedOut:
            return WiFiCallingDNSResult(
                host: host, addresses: [], elapsedMilliseconds: 5000, error: "timed out",
                status: .timedOut)
        case .failed:
            return WiFiCallingDNSResult(
                host: host, addresses: [], elapsedMilliseconds: 3, error: "No such host",
                status: .failed)
        }
    }

    func testEachResolverStatusHasItsOwnLabelAndSummary() {
        let carrier = WiFiCallingCarrier.presets[0]
        let checked = Date(timeIntervalSince1970: 1_700_000_000)

        let resolved = WiFiCallingResultPresentation(
            carrier: carrier, checkedAt: checked,
            results: [result(host: "a", status: .resolved), result(host: "b", status: .empty)])
        XCTAssertEqual(resolved.resolvedCount, 1)
        XCTAssertEqual(resolved.emptyCount, 1)
        XCTAssertEqual(resolved.statusLabel(for: result(host: "a", status: .resolved)), "Resolved")
        XCTAssertEqual(resolved.statusLabel(for: result(host: "b", status: .empty)), "No addresses")
        XCTAssertEqual(resolved.statusLabel(for: result(host: "c", status: .timedOut)), "Timed out")
        XCTAssertEqual(resolved.statusLabel(for: result(host: "d", status: .failed)), "Failed")
        XCTAssertEqual(resolved.summary, "1 of 2 ePDG names resolved.")
        XCTAssertEqual(resolved.tone, .warning)
        XCTAssertTrue(resolved.anyResolved)
        XCTAssertFalse(resolved.allResolved)

        let timedOut = WiFiCallingResultPresentation(
            carrier: carrier, checkedAt: checked,
            results: [result(host: "a", status: .timedOut), result(host: "b", status: .failed)])
        XCTAssertEqual(timedOut.timedOutCount, 1)
        XCTAssertEqual(timedOut.summary, "No ePDG name resolved: 1 lookups timed out.")
        XCTAssertEqual(timedOut.tone, .warning)

        let empty = WiFiCallingResultPresentation(
            carrier: carrier, checkedAt: checked, results: [result(host: "a", status: .empty)])
        XCTAssertEqual(empty.summary, "No ePDG name resolved: the names returned no addresses.")
        XCTAssertEqual(empty.tone, .bad)

        let noResults = WiFiCallingResultPresentation(carrier: carrier, checkedAt: checked, results: [])
        XCTAssertEqual(noResults.summary, "The check returned no resolver results.")
        XCTAssertEqual(noResults.tone, .warning)
    }

    func testCustomCarrierAndCopyKeepMCCMNCAndCheckDate() {
        let carrier = WiFiCallingCarrier(
            name: String(localized: "Custom carrier"), country: "—", mcc: "262", mnc: "01")
        let presentation = WiFiCallingResultPresentation(
            carrier: carrier, checkedAt: Date(timeIntervalSince1970: 1_700_000_000),
            results: [result(host: "epdg.example", status: .resolved)])
        XCTAssertTrue(presentation.carrierDisplayLabel?.contains("262/01") == true)
        let document = WiFiCallingCopy.document(for: presentation)
        XCTAssertTrue(document.text.contains("MCC: 262 · MNC: 01"))
        XCTAssertTrue(document.text.contains("Checked: 2023-11-14T22:13:20Z"))
        XCTAssertTrue(document.text.contains("Outcome: 1 of 1 ePDG names resolved."))
        XCTAssertTrue(document.text.contains("epdg.example\tResolved\t5 ms\t203.0.113.1"))
    }

    func testCarrierValidationNamesTheMissingDetail() {
        XCTAssertNotNil(WiFiCallingCarrierValidation.customProblem(mcc: "", mnc: ""))
        XCTAssertEqual(
            WiFiCallingCarrierValidation.customProblem(mcc: "26", mnc: "01"),
            "MCC must be three digits.")
        XCTAssertEqual(
            WiFiCallingCarrierValidation.customProblem(mcc: "262", mnc: "1"),
            "MNC must be two or three digits.")
        XCTAssertNil(WiFiCallingCarrierValidation.customProblem(mcc: "262", mnc: "01"))
        XCTAssertNil(WiFiCallingCarrierValidation.customProblem(mcc: "310", mnc: "012"))
    }
}

@MainActor
final class WiFiCallingResultModelTests: XCTestCase {
    func testProblemExplainsUnknownCarrierAndInvalidCustomCodes() {
        let model = WiFiCallingToolModel { _ in [] }
        model.presetID = "unknown-carrier"
        XCTAssertNil(model.carrier)
        XCTAssertNotNil(model.carrierProblem)

        model.useCustom = true
        model.customMCC = ""
        model.customMNC = ""
        XCTAssertEqual(model.carrierProblem, "Enter a 3-digit MCC and a 2- or 3-digit MNC.")
        model.customMCC = "262"
        model.customMNC = "1"
        XCTAssertEqual(model.carrierProblem, "MNC must be two or three digits.")
        model.customMNC = "01"
        XCTAssertNil(model.carrierProblem)
        XCTAssertNotNil(model.carrier)

        model.check()
        XCTAssertEqual(model.resultCarrier?.mcc, "262")
        XCTAssertEqual(model.resultCarrier?.mnc, "01")
    }

    func testFinishedCheckStoresDateOutcomeAndCapturedMCCMNC() async {
        let fixed = Date(timeIntervalSince1970: 1_700_000_000)
        let model = WiFiCallingToolModel(
            resolver: { hosts in
                hosts.enumerated().map { index, host in
                    WiFiCallingDNSResult(
                        host: host, addresses: index == 0 ? ["203.0.113.1"] : [],
                        elapsedMilliseconds: 5, error: nil,
                        status: index == 0 ? .resolved : .empty)
                }
            }, clock: { fixed })
        model.useCustom = true
        model.customMCC = "262"
        model.customMNC = "01"
        model.check()
        while model.isChecking { await Task.yield() }

        XCTAssertEqual(model.checkedAt, fixed)
        XCTAssertEqual(model.resultCarrier?.mcc, "262")
        XCTAssertEqual(model.resultCarrier?.mnc, "01")
        XCTAssertEqual(model.resultPresentation.resolvedCount, 1)
        XCTAssertEqual(model.resultPresentation.emptyCount, 1)
        XCTAssertEqual(model.resultPresentation.checkedAt, fixed)
        XCTAssertFalse(model.isChecking)

        // The inputs are editable again after the check.
        model.presetID = WiFiCallingCarrier.presets[1].id
        XCTAssertFalse(model.isChecking)
    }

    func testResultStaysWithTheCapturedCarrierAndFlagsAnotherSelection() async {
        let model = WiFiCallingToolModel { hosts in
            hosts.map {
                WiFiCallingDNSResult(
                    host: $0, addresses: ["203.0.113.1"], elapsedMilliseconds: 5, error: nil)
            }
        }
        let carrierA = model.carrier!
        model.check()
        while model.isChecking { await Task.yield() }
        XCTAssertEqual(model.resultCarrier, carrierA)
        XCTAssertFalse(model.resultIsForAnotherCarrier)

        model.presetID = WiFiCallingCarrier.presets[1].id
        // Switching after completion clears the old result instead of
        // relabelling it under the new carrier.
        XCTAssertNil(model.resultCarrier)
        XCTAssertTrue(model.results.isEmpty)
        XCTAssertFalse(model.resultIsForAnotherCarrier)
    }

    func testEmptyResolverResultsStillHaveAnOutcomeAndDate() async {
        let fixed = Date(timeIntervalSince1970: 1_700_000_000)
        let model = WiFiCallingToolModel(resolver: { _ in [] }, clock: { fixed })
        model.check()
        while model.isChecking { await Task.yield() }
        XCTAssertEqual(model.checkedAt, fixed)
        XCTAssertNotNil(model.resultCarrier)
        XCTAssertEqual(model.resultPresentation.summary, "The check returned no resolver results.")
        XCTAssertEqual(model.resultPresentation.tone, .warning)
        XCTAssertNotNil(model.errorMessage)
    }
}
