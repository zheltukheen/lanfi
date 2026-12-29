import XCTest

final class ActiveScanTests: XCTestCase {
    private actor Scanner: WiFiScanning {
        let requests: AsyncStream<String>
        private let events: AsyncStream<String>.Continuation
        private var waiting: [String: CheckedContinuation<ScanOutcome, Error>] = [:]

        init() {
            (requests, events) = AsyncStream.makeStream()
        }

        func scan() async throws -> [NetworkModel] { XCTFail("Expected a context"); return [] }

        func scan(context: ScanContext) async throws -> ScanOutcome {
            let name = context.interfaceName ?? ""
            return try await withCheckedThrowingContinuation { continuation in
                waiting[name] = continuation
                events.yield(name)
            }
        }

        func complete(_ name: String, failed: Bool = false) {
            guard let continuation = waiting.removeValue(forKey: name) else {
                XCTFail("Missing request")
                return
            }
            if failed {
                continuation.resume(throwing: CocoaError(.fileReadUnknown))
            } else {
                continuation.resume(returning: ScanOutcome(networks: [], interfaceName: name, connectedBSSID: name))
            }
        }
    }

    @MainActor
    func testOnlyLatestInterfaceRunsAfterCancelledScan() async throws {
        let scanner = Scanner()
        var requests = scanner.requests.makeAsyncIterator()
        let scan = ActiveScan()
        var selected = "A"
        var published: [String] = []
        var replacements = 0
        var next: Task<Void, Never>?
        func start() -> Task<Void, Never>? {
            scan.start(scanner: scanner, context: ScanContext(interfaceName: selected)) { result in
                published.append((try? result.get().connectedBSSID) ?? "failure")
            } finish: { replace in
                if replace {
                    replacements += 1
                    next = start()
                }
            }
        }
        let first = try XCTUnwrap(start())
        let a = await requests.next()
        XCTAssertEqual(a, "A")
        selected = "B"
        scan.deferReplacement()
        selected = "C"
        scan.deferReplacement()
        XCTAssertTrue(scan.isRunning)
        XCTAssertNil(start())
        await scanner.complete("A")
        await first.value
        let last = try XCTUnwrap(next)
        let c = await requests.next()
        XCTAssertEqual(c, "C")
        XCTAssertTrue(published.isEmpty)
        await scanner.complete("C")
        await last.value
        XCTAssertEqual(published, ["C"])
        XCTAssertEqual(replacements, 1)
        XCTAssertFalse(scan.isRunning)
    }

    @MainActor
    func testInvalidatedFailureCannotConsumeNewDeferredRequest() async throws {
        let scanner = Scanner()
        var requests = scanner.requests.makeAsyncIterator()
        let scan = ActiveScan()
        var finishes: [Bool] = []
        var publications = 0
        func start(_ interface: String) -> Task<Void, Never>? {
            scan.start(scanner: scanner, context: ScanContext(interfaceName: interface)) { _ in
                publications += 1
            } finish: {
                finishes.append($0)
            }
        }
        let old = try XCTUnwrap(start("A"))
        _ = await requests.next()
        scan.invalidate()
        let current = try XCTUnwrap(start("B"))
        _ = await requests.next()
        scan.deferReplacement()
        await scanner.complete("A", failed: true)
        await old.value
        XCTAssertTrue(scan.isRunning)
        XCTAssertTrue(finishes.isEmpty)
        await scanner.complete("B", failed: true)
        await current.value
        XCTAssertEqual(finishes, [true])
        XCTAssertEqual(publications, 0)
        XCTAssertFalse(scan.isRunning)
    }
}
