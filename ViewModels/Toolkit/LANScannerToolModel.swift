import LanFiCore
import Foundation
import SwiftUI

// MARK: - LAN scanner

@MainActor
final class LANScannerToolModel: ObservableObject {
    @Published private(set) var result: LANScanResult?
    @Published private(set) var isScanning = false
    @Published var errorMessage: String?
    @Published var selectedID: String?
    @Published var activeSheet: LANScannerSheet?
    @Published private(set) var serviceDetails: [String: [UInt16: String]] = [:]
    @Published private(set) var savedResult: LANScanResult?
    @Published private(set) var savedError: String?
    @Published private(set) var newMACs: Set<String> = []
    /// Every device seen before, with its authorization flag. Empty until the
    /// first guarded scan seeds it.
    @Published private(set) var inventory: DeviceInventoryState
    /// The last switch read, kept so the device inspector can show where a MAC
    /// was learned after the lookup sheet closes.
    @Published private(set) var switchInventory: SwitchInventory?
    @Published private(set) var switchHost: String?
    /// The switches that answered for the device, in read order. Two steps mean
    /// the device was behind an uplink and the edge port is on the second one.
    @Published private(set) var switchPath: SwitchPath?
    @Published var guardEnabled: Bool {
        didSet {
            defaults.set(guardEnabled, forKey: Self.guardKey)
            if guardEnabled, let result {
                // Adopt what is on screen now so switching the guard on does
                // not announce the whole network as new.
                absorb(result)
            } else if !guardEnabled {
                newMACs = []
            }
        }
    }

    private static let guardKey = AppSettingsKey.lanGuardEnabled.rawValue
    private let defaults = UserDefaults.standard
    private let guardStore: LANGuardStore
    private let historyStore: LANScanHistoryStore
    private let notifier: any UserNotifying
    private var task: Task<Void, Never>?

    init(
        notifier: any UserNotifying = SystemUserNotifier(),
        guardStore: LANGuardStore = LANGuardStore(),
        historyStore: LANScanHistoryStore = LANScanHistoryStore()
    ) {
        self.notifier = notifier
        self.guardStore = guardStore
        self.historyStore = historyStore
        inventory = guardStore.loadState()
        guardEnabled = defaults.bool(forKey: Self.guardKey)
        savedResult = historyStore.load()
    }

    var devices: [LANDevice] { result?.devices ?? [] }

    var selectedSubnet: String { result?.subnet ?? String(localized: "Not scanned") }

    /// Devices trusted on the subnet that is on screen, not everywhere.
    var authorizedKeys: Set<String> { inventory.authorizedKeys(in: result?.subnet) }

    /// Devices on screen that the user has not confirmed as belonging here.
    var unverifiedDevices: [LANDevice] {
        devices.filter { !isAuthorized($0) }
    }

    /// Known devices that this scan did not return.
    var missingDevices: [DeviceInventoryEntry] {
        let seen = Set(devices.map(deviceKey))
        return inventory.entries(in: result?.subnet)
            .filter { !seen.contains($0.key) }
            .sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    func scan() {
        guard !isScanning else { return }
        isScanning = true
        errorMessage = nil
        let known = Set(inventory.entries.values.map(\.key))
        let guarding = guardEnabled
        task = Task { [weak self] in
            guard let self else { return }
            do {
                let scan = try await LANScannerService().scan(
                    knownMACs: known, guardEnabled: guarding)
                if Task.isCancelled { return }
                self.accept(scan)
                self.applyGuard(scan)
            } catch {
                self.errorMessage = error.localizedDescription
            }
            self.isScanning = false
            self.task = nil
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        isScanning = false
    }

    /// Shows a finished scan, keeps the selected stable ID when it still
    /// exists, and stores the result as the last saved scan.
    func accept(_ scan: LANScanResult) {
        result = scan
        serviceDetails.removeAll()
        if selectedID == nil || !scan.devices.contains(where: { $0.id == selectedID }) {
            selectedID = scan.devices.first?.id
        }
        if case .switchLookup(let device) = activeSheet,
            !scan.devices.contains(where: { $0.id == device.id })
        {
            activeSheet = nil
        }
        if historyStore.save(scan) {
            savedResult = scan
            savedError = nil
        } else {
            savedError = String(
                format: String(localized: "Could not save the last scan: %@"),
                historyStore.lastError ?? String(localized: "The file could not be written."))
        }
    }

    func clear() {
        stop()
        result = nil
        selectedID = nil
        serviceDetails.removeAll()
        activeSheet = nil
        newMACs = []
        errorMessage = nil
    }

    var selectedDevice: LANDevice? {
        guard let selectedID else { return nil }
        return devices.first { $0.id == selectedID }
    }

    func select(_ id: String?) {
        guard let id else { selectedID = nil; return }
        guard devices.contains(where: { $0.id == id }) else { return }
        selectedID = id
    }

    func openDiscover() { activeSheet = .discover }

    func openSwitchLookup() {
        guard let device = selectedDevice else { return }
        activeSheet = .switchLookup(device)
    }

    func closeSheet() { activeSheet = nil }

    /// Only the selected device gets service details, keyed by its stable ID.
    func detail(for device: LANDevice, port: UInt16) -> String? {
        guard selectedDevice?.id == device.id else { return nil }
        return serviceDetails[device.id]?[port] ?? device.banners[port]
    }

    func setServiceDetails(_ details: [UInt16: String], for deviceID: String) {
        guard devices.contains(where: { $0.id == deviceID }) else { return }
        serviceDetails[deviceID] = details
    }

    var presentation: LANScannerPresentation {
        LANScannerPresentation(
            result: result, savedResult: savedResult, savedAt: savedResult?.scannedAt,
            isScanning: isScanning, errorMessage: errorMessage, savedError: savedError,
            selectedID: selectedID)
    }

    // MARK: - Inventory

    func deviceKey(_ device: LANDevice) -> String { device.mac ?? device.ip }

    func isAuthorized(_ device: LANDevice) -> Bool {
        inventory.authorizedKeys(in: result?.subnet).contains(deviceKey(device))
    }

    func authorize(_ device: LANDevice) {
        let key = deviceKey(device)
        var state = inventory
        state.authorize([key], in: result?.subnet)
        inventory = state
        guardStore.save(state)
        newMACs.remove(key)
    }

    func authorizeAll() {
        var state = inventory
        state.authorizeAll(in: result?.subnet)
        inventory = state
        guardStore.save(state)
        newMACs = []
    }

    private func absorb(_ scan: LANScanResult) {
        let change = DeviceInventoryEvaluator.evaluate(
            state: inventory, observed: records(scan), subnet: scan.subnet,
            interfaceName: scan.interfaceName)
        inventory = change.state
        guardStore.save(change.state)
    }

    private func applyGuard(_ scan: LANScanResult) {
        guard guardEnabled else { return }
        let change = DeviceInventoryEvaluator.evaluate(
            state: inventory, observed: records(scan), subnet: scan.subnet,
            interfaceName: scan.interfaceName)
        inventory = change.state
        guardStore.save(change.state)
        newMACs = Set(change.added.map(\.key))
        guard !change.added.isEmpty else { return }
        let names = change.added.map(\.name).prefix(3).joined(separator: ", ")
        Task {
            await notifier.notify(
                title: "New device on \(scan.subnet)", body: names)
        }
    }

    private func records(_ scan: LANScanResult) -> [LANDeviceRecord] {
        scan.devices.map { LANDeviceRecord(key: deviceKey($0), name: $0.displayName) }
    }

    // MARK: - Switch

    func applySwitchPath(_ path: SwitchPath, inventory: SwitchInventory, host: String) {
        switchInventory = inventory
        switchHost = host
        switchPath = path
    }

    func device(id: String) -> LANDevice? {
        devices.first { $0.id == id }
    }

    func clearSwitchInventory() {
        switchInventory = nil
        switchHost = nil
        switchPath = nil
    }

    func switchPort(for device: LANDevice) -> SwitchPortEntry? {
        guard let mac = device.mac else { return nil }
        return switchInventory?.bridge.port(forMAC: mac)
    }
}
