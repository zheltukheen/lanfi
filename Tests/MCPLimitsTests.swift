import XCTest
@testable import LanFi

final class MCPLimitsTests: XCTestCase {
    func testOutputBudgetLeavesSmallTextUnchanged() {
        XCTAssertEqual(MCPOutputBudget.cap("short"), "short")
    }

    func testOutputBudgetCapsWithoutSplittingCharacters() {
        let text = String(repeating: "ж", count: 20_000)
        let capped = MCPOutputBudget.cap(text)
        XCTAssertLessThanOrEqual(capped.utf8.count, MCPOutputBudget.maxBytes + 200)
        XCTAssertTrue(capped.contains("[truncated:"), capped.suffix(120).description)
        XCTAssertTrue(capped.hasSuffix("bytes. Narrow the request or use a limit/path argument.]"))
        XCTAssertNotNil(capped.data(using: .utf8))
    }

    func testProbeGateSerializesSameProbeAndReleases() async {
        let gate = MCPProbeGate()
        let first = await gate.acquire("lanfi_traceroute")
        XCTAssertNil(first)
        let second = await gate.acquire("lanfi_traceroute")
        XCTAssertNotNil(second)
        XCTAssertTrue(second?.contains("already running") == true)
        await gate.release("lanfi_traceroute")
        let third = await gate.acquire("lanfi_traceroute")
        XCTAssertNil(third)
        await gate.release("lanfi_traceroute")
    }

    func testProbeGateIgnoresLocalReadTools() async {
        let gate = MCPProbeGate()
        let first = await gate.acquire("lanfi_info")
        let second = await gate.acquire("lanfi_info")
        XCTAssertNil(first)
        XCTAssertNil(second)
        await gate.release("lanfi_info")
    }
}
