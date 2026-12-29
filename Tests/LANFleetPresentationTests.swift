import LanFiCore
import XCTest

private struct LANNoopNotifier: UserNotifying {
    func notify(title: String, body: String) async {}
}

@MainActor
final class LANScannerPresentationTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("lanfi-lan-e09-\(UUID().uuidString)", isDirectory: true)
    }

    private func device(
        ip: String, mac: String?, hostname: String? = nil, ports: [UInt16] = [],
        gateway: Bool = false
    ) -> LANDevice {
        LANDevice(
            ip: ip, mac: mac, vendor: "Fixture Vendor", hostname: hostname, openPorts: ports,
            latencyMilliseconds: 4, isGateway: gateway, isThisMac: false, isNew: false)
    }

    private func scan(
        _ devices: [LANDevice], subnet: String = "192.168.1.0/24",
        at date: Date? = nil
    ) -> LANScanResult {
        LANScanResult(
            interfaceName: "en0", subnet: subnet, gateway: "192.168.1.1", devices: devices,
            scannedAt: date ?? now)
    }

    private func model(directory: URL) -> LANScannerToolModel {
        LANScannerToolModel(
            notifier: LANNoopNotifier(),
            guardStore: LANGuardStore(directory: directory),
            historyStore: LANScanHistoryStore(directory: directory))
    }

    func testPhaseDistinguishesIdleScanningEmptyAndFailure() {
        let idle = LANScannerPresentation(
            result: nil, savedResult: nil, savedAt: nil, isScanning: false,
            errorMessage: nil, savedError: nil, selectedID: nil)
        XCTAssertEqual(idle.phase, .idle)
        XCTAssertEqual(idle.statusText, "Ready")

        let scanning = LANScannerPresentation(
            result: nil, savedResult: nil, savedAt: nil, isScanning: true,
            errorMessage: nil, savedError: nil, selectedID: nil)
        XCTAssertEqual(scanning.phase, .scanning)
        XCTAssertEqual(scanning.statusText, "Scanning…")

        let empty = LANScannerPresentation(
            result: scan([]), savedResult: nil, savedAt: nil, isScanning: false,
            errorMessage: nil, savedError: nil, selectedID: nil)
        XCTAssertEqual(empty.phase, .empty)
        XCTAssertEqual(empty.statusText, "No devices")

        let loaded = LANScannerPresentation(
            result: scan([device(ip: "192.168.1.2", mac: "AA:BB:CC:DD:EE:01", ports: [80])]),
            savedResult: nil, savedAt: nil, isScanning: false, errorMessage: nil,
            savedError: nil, selectedID: nil)
        XCTAssertEqual(loaded.phase, .loaded(count: 1))
        XCTAssertTrue(loaded.statusText.contains("1 devices"))
        XCTAssertTrue(loaded.statusText.contains("1 open ports"))

        let failed = LANScannerPresentation(
            result: scan([device(ip: "192.168.1.2", mac: "AA:BB:CC:DD:EE:01")]),
            savedResult: nil, savedAt: nil, isScanning: false, errorMessage: "No route",
            savedError: nil, selectedID: nil)
        XCTAssertEqual(failed.phase, .failed("No route"))
        XCTAssertTrue(failed.showsPreviousResult)
        XCTAssertEqual(failed.selectedDevice, nil)
    }

    func testSelectionUsesStableIDAndDoesNotShowABannerFromAnotherDevice() {
        let first = device(ip: "192.168.1.2", mac: "AA:BB:CC:DD:EE:01", ports: [80])
        let second = device(ip: "192.168.1.3", mac: "AA:BB:CC:DD:EE:02", ports: [22])
        let presentation = LANScannerPresentation(
            result: scan([first, second]), savedResult: nil, savedAt: nil, isScanning: false,
            errorMessage: nil, savedError: nil, selectedID: second.id)
        XCTAssertEqual(presentation.selectedDevice?.id, second.id)
        XCTAssertEqual(presentation.selectedDevice?.mac, "AA:BB:CC:DD:EE:02")

        let missing = LANScannerPresentation(
            result: scan([first, second]), savedResult: nil, savedAt: nil, isScanning: false,
            errorMessage: nil, savedError: nil, selectedID: "gone")
        XCTAssertNil(missing.selectedDevice)

        XCTAssertEqual(
            presentation.contextLine,
            "Interface en0 · 192.168.1.0/24 · scanned \(now.formatted(date: .abbreviated, time: .shortened))")
    }

    func testModelKeepsSelectionByIDAndClearsStaleServiceDetails() {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let subject = model(directory: directory)
        let first = device(ip: "192.168.1.2", mac: "AA:BB:CC:DD:EE:01", ports: [80])
        let second = device(ip: "192.168.1.3", mac: "AA:BB:CC:DD:EE:02", ports: [22])
        subject.accept(scan([first, second]))
        XCTAssertEqual(subject.selectedID, first.id)

        subject.setServiceDetails([80: "Fixture HTTP banner"], for: first.id)
        XCTAssertEqual(subject.detail(for: first, port: 80), "Fixture HTTP banner")

        subject.select(second.id)
        XCTAssertEqual(subject.selectedDevice?.id, second.id)
        XCTAssertNil(subject.detail(for: first, port: 80))
        subject.select("unknown-id")
        XCTAssertEqual(subject.selectedID, second.id)

        subject.select(first.id)
        subject.accept(scan([first, second], at: now.addingTimeInterval(5)))
        XCTAssertEqual(subject.selectedID, first.id)
        XCTAssertNil(subject.detail(for: first, port: 80))

        subject.accept(scan([second], at: now.addingTimeInterval(10)))
        XCTAssertEqual(subject.selectedID, second.id)
        XCTAssertNil(subject.detail(for: first, port: 80))
    }

    func testSavedScanIsSeparateAndLoadsInANewModel() {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let subject = model(directory: directory)
        let saved = scan(
            [device(ip: "192.168.1.2", mac: "AA:BB:CC:DD:EE:01", hostname: "fixture")],
            subnet: "10.0.0.0/24", at: now.addingTimeInterval(-60))
        subject.accept(saved)
        XCTAssertEqual(subject.savedResult, saved)
        XCTAssertFalse(subject.presentation.showsSavedResult)

        let fresh = model(directory: directory)
        XCTAssertEqual(fresh.savedResult, saved)
        XCTAssertNil(fresh.result)
        XCTAssertTrue(fresh.presentation.showsSavedResult)
        XCTAssertTrue(fresh.presentation.savedSummary?.contains("10.0.0.0/24") == true)

        fresh.accept(scan([], subnet: "192.168.1.0/24", at: now))
        XCTAssertEqual(fresh.result?.subnet, "192.168.1.0/24")
        XCTAssertEqual(fresh.savedResult?.subnet, "192.168.1.0/24")
    }

    func testSavedScanFailureIsReportedAndKeepsTheCurrentResult() {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        try? FileManager.default.createDirectory(
            at: directory.appendingPathComponent("lan-last-scan.json"),
            withIntermediateDirectories: true)
        let subject = model(directory: directory)
        subject.accept(scan([device(ip: "192.168.1.2", mac: "AA:BB:CC:DD:EE:01")]))
        XCTAssertNil(subject.savedResult)
        XCTAssertNotNil(subject.presentation.savedError)
        XCTAssertEqual(subject.presentation.phase, .loaded(count: 1))
    }

    func testSheetKeepsItsDeviceAcrossScanChangesAndReopensWithCurrentSelection() {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let subject = model(directory: directory)
        let first = device(ip: "192.168.1.2", mac: "AA:BB:CC:DD:EE:01")
        let second = device(ip: "192.168.1.3", mac: "AA:BB:CC:DD:EE:02")
        subject.accept(scan([first, second]))

        subject.select(first.id)
        subject.openSwitchLookup()
        XCTAssertEqual(subject.activeSheet, .switchLookup(first))

        subject.closeSheet()
        subject.select(second.id)
        subject.openSwitchLookup()
        XCTAssertEqual(subject.activeSheet, .switchLookup(second))

        subject.accept(scan([first], at: now.addingTimeInterval(5)))
        XCTAssertNil(subject.activeSheet)
        subject.openDiscover()
        XCTAssertEqual(subject.activeSheet, .discover)
    }

    func testScanArchiveRoundTripsFictionalFixture() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let fixture = scan([
            device(ip: "192.168.1.2", mac: "AA:BB:CC:DD:EE:01", hostname: "fake-nas", ports: [80])
        ])
        let store = LANScanHistoryStore(directory: directory)
        XCTAssertTrue(store.save(fixture))
        XCTAssertEqual(store.load(), fixture)
    }
}

final class DeviceShelfPresentationTests: XCTestCase {
    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    private func temporaryDirectory() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("lanfi-shelf-e09-\(UUID().uuidString)", isDirectory: true)
    }

    private func device(
        ip: String, mac: String?, hostname: String? = nil, ports: [UInt16] = []
    ) -> LANDevice {
        LANDevice(
            ip: ip, mac: mac, vendor: "Fixture Vendor", hostname: hostname, openPorts: ports,
            latencyMilliseconds: 3, isGateway: false, isThisMac: false, isNew: false)
    }

    private func scan(_ devices: [LANDevice], at date: Date? = nil) -> LANScanResult {
        LANScanResult(
            interfaceName: "en0", subnet: "192.168.1.0/24", gateway: "192.168.1.1",
            devices: devices, scannedAt: date ?? now)
    }

    func testRevealSelectsExactShelfEntryAndResetsFilters() {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = DeviceShelfViewModel(store: DeviceShelfStore(directory: directory))
        let first = device(ip: "192.168.1.2", mac: "AA:BB:CC:DD:EE:01", hostname: "fake-one")
        let second = device(ip: "192.168.1.3", mac: "AA:BB:CC:DD:EE:02", hostname: "fake-two")
        model.merge(scan([first, second]))
        XCTAssertEqual(model.saveState, .saved)

        model.filter = .favourites
        model.toggleFavourite(second.id)
        model.searchText = "no-such-name"
        model.searchText = ""

        XCTAssertTrue(model.reveal(first))
        XCTAssertEqual(model.filter, .all)
        XCTAssertEqual(model.searchText, "")
        XCTAssertEqual(model.selectedDevice?.mac, "AA:BB:CC:DD:EE:01")

        let missing = device(ip: "192.168.1.9", mac: "AA:BB:CC:DD:EE:09", hostname: "absent")
        XCTAssertFalse(model.reveal(missing))
        XCTAssertEqual(model.notice?.tone, .error)
        XCTAssertTrue(model.notice?.text.contains("absent") == true)
    }

    func testDeepLinkWithUnknownTagShowsErrorAndSelectsKnownTag() {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = DeviceShelfViewModel(store: DeviceShelfStore(directory: directory))
        model.merge(scan([device(ip: "192.168.1.2", mac: "AA:BB:CC:DD:EE:01")]))
        let tag = try? XCTUnwrap(model.devices.first?.assetTag)
        XCTAssertFalse(model.reveal(assetTag: "LF-MISSING"))
        XCTAssertEqual(model.notice?.tone, .error)
        XCTAssertTrue(model.notice?.text.contains("LF-MISSING") == true)

        if let tag {
            XCTAssertTrue(model.reveal(assetTag: tag.lowercased()))
            XCTAssertEqual(model.selectedID, model.devices.first?.id)
        }
    }

    func testFilterNeverLeavesAHiddenDeviceInTheInspector() {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = DeviceShelfViewModel(store: DeviceShelfStore(directory: directory))
        let first = device(ip: "192.168.1.2", mac: "AA:BB:CC:DD:EE:01", hostname: "fake-one")
        let second = device(ip: "192.168.1.3", mac: "AA:BB:CC:DD:EE:02", hostname: "fake-two")
        model.merge(scan([first, second]))
        model.selectedID = model.devices.first { $0.mac == "AA:BB:CC:DD:EE:01" }?.id
        XCTAssertEqual(model.selectedDevice?.mac, "AA:BB:CC:DD:EE:01")

        model.toggleFavourite(model.devices.first { $0.mac == "AA:BB:CC:DD:EE:02" }?.id ?? "")
        model.filter = .favourites
        XCTAssertEqual(model.selectedDevice?.mac, "AA:BB:CC:DD:EE:02")

        model.searchText = "no-such-name"
        XCTAssertTrue(model.filteredDevices.isEmpty)
        XCTAssertNil(model.selectedID)
        XCTAssertNil(model.selectedDevice)
    }

    func testNotesAndFavouritePersistAndFailedWriteIsReported() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = DeviceShelfViewModel(store: DeviceShelfStore(directory: directory))
        model.merge(scan([device(ip: "192.168.1.2", mac: "AA:BB:CC:DD:EE:01")]))
        let id = try XCTUnwrap(model.devices.first?.id)
        model.setNotes("fixture note", for: id)
        model.toggleFavourite(id)
        model.markDraftUnsaved()
        XCTAssertEqual(model.saveState, .unsaved)

        let reloaded = DeviceShelfViewModel(store: DeviceShelfStore(directory: directory))
        XCTAssertEqual(reloaded.device(id: id)?.notes, "fixture note")
        XCTAssertEqual(reloaded.device(id: id)?.isFavourite, true)

        let blocked = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: blocked) }
        try FileManager.default.createDirectory(
            at: blocked.appendingPathComponent("device-shelf.json"),
            withIntermediateDirectories: true)
        let failing = DeviceShelfViewModel(store: DeviceShelfStore(directory: blocked))
        failing.merge(scan([device(ip: "192.168.1.2", mac: "AA:BB:CC:DD:EE:01")]))
        guard case .failed = failing.saveState else {
            return XCTFail("A failed shelf write must not look saved")
        }
        XCTAssertEqual(failing.notice?.tone, .error)
    }

    func testFictionalLabelExportSucceedsAndReportsWriteFailure() throws {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = DeviceShelfViewModel(store: DeviceShelfStore(directory: directory))
        model.merge(
            scan([
                device(
                    ip: "192.168.1.2", mac: "AA:BB:CC:DD:EE:01", hostname: "fake-label",
                    ports: [80])
            ]))
        let id = try XCTUnwrap(model.devices.first?.id)
        let tag = try XCTUnwrap(model.devices.first?.assetTag)

        let pdfURL = directory.appendingPathComponent("fake-labels.pdf")
        let pdf = model.saveExport(.labelsPDF, to: pdfURL)
        XCTAssertTrue(pdf.succeeded)
        let pdfData = try Data(contentsOf: pdfURL)
        XCTAssertEqual(String(decoding: pdfData.prefix(5), as: UTF8.self), "%PDF-")

        let pngURL = directory.appendingPathComponent("fake-label.png")
        let png = model.saveExport(.labelPNG(id: id), to: pngURL)
        XCTAssertTrue(png.succeeded)
        let pngData = try Data(contentsOf: pngURL)
        XCTAssertEqual(Array(pngData.prefix(4)), [0x89, 0x50, 0x4E, 0x47])
        XCTAssertFalse(DeviceShelfAsset.deepLink(for: tag).contains("AA:BB"))
        XCTAssertTrue(DeviceShelfAsset.deepLink(for: tag).hasSuffix(tag))

        let failed = model.saveExport(.labelsPDF, to: directory)
        XCTAssertFalse(failed.succeeded)
        XCTAssertEqual(model.notice?.tone, .error)
        XCTAssertTrue(failed.message.contains("Could not write"))

        let csvURL = directory.appendingPathComponent("fake-devices.csv")
        XCTAssertTrue(model.saveExport(.csv, to: csvURL).succeeded)
        XCTAssertTrue(try String(contentsOf: csvURL, encoding: .utf8).contains("fake-label"))
    }

    func testEmptyShelfLabelExportFailsWithAnExplicitMessage() {
        let directory = temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: directory) }
        let model = DeviceShelfViewModel(store: DeviceShelfStore(directory: directory))
        let result = model.saveExport(.labelsPDF, to: directory.appendingPathComponent("none.pdf"))
        XCTAssertFalse(result.succeeded)
        XCTAssertEqual(model.notice?.tone, .error)
    }
}

final class SwitchLookupPresentationTests: XCTestCase {
    private let device = LANDevice(
        ip: "192.168.1.20", mac: "AA:BB:CC:DD:EE:01", vendor: "Fixture Vendor",
        hostname: "fake-client", openPorts: [], latencyMilliseconds: 3, isGateway: false,
        isThisMac: false, isNew: false)

    private func inventory(
        entry: SwitchPortEntry? = nil, neighbour: LLDPNeighbour? = nil,
        hasTable: Bool = true
    ) -> SwitchInventory {
        let ports = entry.map { [$0] } ?? []
        return SwitchInventory(
            bridge: BridgeTable(
                ports: ports, vlanNames: entry?.vlan.map { [$0: "Fixture VLAN"] } ?? [:],
                hasForwardingTable: hasTable),
            neighbours: neighbour.map { [$0] } ?? [])
    }

    func testIdleReadingAndUnavailableNeverShowAFoundPort() {
        let found = inventory(
            entry: SwitchPortEntry(
                mac: "AA:BB:CC:DD:EE:01", bridgePort: 3, vlan: 20, interfaceIndex: 5,
                portName: "Gi1/0/5"))

        let idle = SwitchLookupPresentation(
            device: device, host: "192.168.1.1", inventory: nil, path: nil,
            errorMessage: nil, isReading: false, onlyThisDevice: true)
        XCTAssertEqual(idle.outcome, .idle)

        let reading = SwitchLookupPresentation(
            device: device, host: "192.168.1.1", inventory: found, path: nil,
            errorMessage: nil, isReading: true, onlyThisDevice: true)
        XCTAssertEqual(reading.outcome, .reading)

        let failed = SwitchLookupPresentation(
            device: device, host: "192.168.1.1", inventory: found, path: nil,
            errorMessage: "Lookup failed: timeout", isReading: false, onlyThisDevice: true)
        XCTAssertEqual(failed.outcome, .unavailable("Lookup failed: timeout"))

        let partial = SwitchLookupPresentation(
            device: device, host: "192.168.1.1",
            inventory: inventory(
                entry: SwitchPortEntry(mac: "AA:BB:CC:DD:EE:01", bridgePort: 3),
                hasTable: false),
            path: nil, errorMessage: nil, isReading: false, onlyThisDevice: true)
        guard case .unavailable = partial.outcome else {
            return XCTFail("A switch without a forwarding table is unavailable, not found")
        }
    }

    func testEmptyTableNoMACAndNotFoundAreSeparateOutcomes() {
        let empty = SwitchLookupPresentation(
            device: device, host: "192.168.1.1", inventory: inventory(), path: nil,
            errorMessage: nil, isReading: false, onlyThisDevice: true)
        XCTAssertEqual(empty.outcome, .emptyForwardingTable)

        let noMACDevice = LANDevice(
            ip: "192.168.1.21", mac: nil, vendor: nil, hostname: nil, openPorts: [],
            latencyMilliseconds: nil, isGateway: false, isThisMac: false, isNew: false)
        let noMAC = SwitchLookupPresentation(
            device: noMACDevice, host: "192.168.1.1",
            inventory: inventory(
                entry: SwitchPortEntry(
                    mac: "AA:BB:CC:DD:EE:99", bridgePort: 3, portName: "Gi1/0/5")),
            path: nil, errorMessage: nil, isReading: false, onlyThisDevice: false)
        XCTAssertEqual(noMAC.outcome, .noMAC)

        let other = SwitchLookupPresentation(
            device: device, host: "192.168.1.1",
            inventory: inventory(
                entry: SwitchPortEntry(
                    mac: "AA:BB:CC:DD:EE:99", bridgePort: 3, portName: "Gi1/0/5")),
            path: nil, errorMessage: nil, isReading: false, onlyThisDevice: false)
        XCTAssertEqual(other.outcome, .notFound(host: "192.168.1.1"))
        XCTAssertEqual(other.entries.count, 1)

        let only = SwitchLookupPresentation(
            device: device, host: "192.168.1.1",
            inventory: inventory(
                entry: SwitchPortEntry(
                    mac: "AA:BB:CC:DD:EE:99", bridgePort: 3, portName: "Gi1/0/5")),
            path: nil, errorMessage: nil, isReading: false, onlyThisDevice: true)
        XCTAssertTrue(only.entries.isEmpty)
    }

    func testFoundDetailsKeepMissingVLANAndUplinkExplicit() {
        let entry = SwitchPortEntry(mac: "AA:BB:CC:DD:EE:01", bridgePort: 7)
        let neighbour = LLDPNeighbour(localPort: 7, systemName: "core-sw", portID: "Gi0/1")
        let presentation = SwitchLookupPresentation(
            device: device, host: "192.168.1.1",
            inventory: inventory(entry: entry, neighbour: neighbour), path: nil,
            errorMessage: nil, isReading: false, onlyThisDevice: true)
        guard case .found(let details) = presentation.outcome else {
            return XCTFail("The real row must be found")
        }
        XCTAssertEqual(details.locationLine, "port 7")
        XCTAssertEqual(details.uplink, "core-sw · Gi0/1")
        XCTAssertTrue(details.notes.contains("The switch did not report a VLAN for this port."))
        XCTAssertTrue(
            details.notes.contains(
                "The switch did not report a port name; the port number is shown."))
        XCTAssertFalse(details.isPartial)

        let path = SwitchPath(
            mac: "AA:BB:CC:DD:EE:01",
            steps: [
                SwitchPathStep(host: "192.168.1.1", portLabel: "port 7", nextHop: neighbour)
            ])
        let partial = SwitchLookupPresentation(
            device: device, host: "192.168.1.1",
            inventory: inventory(entry: entry, neighbour: neighbour), path: path,
            errorMessage: nil, isReading: false, onlyThisDevice: true)
        guard case .found(let partialDetails) = partial.outcome else {
            return XCTFail("A transit row is still a real row, but marked partial")
        }
        XCTAssertTrue(partialDetails.isPartial)
        XCTAssertEqual(partialDetails.pendingHop, neighbour)
        XCTAssertTrue(partialDetails.headline.contains("behind an uplink"))
        XCTAssertTrue(
            partialDetails.notes.contains(
                "This switch did not advertise a management address for its uplink. Enter the next switch's address and read again."
            ))
    }

    func testNamedVLANAndFullPathUseTheReportedValues() {
        let entry = SwitchPortEntry(
            mac: "AA:BB:CC:DD:EE:01", bridgePort: 3, vlan: 20, interfaceIndex: 5,
            portName: "Gi1/0/5")
        let presentation = SwitchLookupPresentation(
            device: device, host: "192.168.1.1",
            inventory: inventory(
                entry: entry,
                neighbour: LLDPNeighbour(
                    localPort: 5, systemName: "core-sw", portID: "Gi0/24",
                    managementAddress: "192.168.1.2")),
            path: nil, errorMessage: nil, isReading: false, onlyThisDevice: true)
        guard case .found(let details) = presentation.outcome else {
            return XCTFail("The real row must be found")
        }
        XCTAssertEqual(details.locationLine, "Gi1/0/5 · VLAN 20 · Fixture VLAN")
        XCTAssertEqual(details.headline, "Learned on Gi1/0/5 · VLAN 20 · Fixture VLAN")
        XCTAssertTrue(details.notes.isEmpty)
        XCTAssertEqual(presentation.forwardingSummary, "1 ports · 1 VLANs")
    }
}
