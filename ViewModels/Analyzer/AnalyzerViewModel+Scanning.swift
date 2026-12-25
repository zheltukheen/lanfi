import Foundation
import Combine
import CoreWLAN
import LanFiCore
import AppKit
import SwiftUI
import CoreLocation
import UniformTypeIdentifiers

extension AnalyzerViewModel {
    // MARK: - Scanning Loop

    enum ScanRefreshOrigin {
        case manual
        case automatic
        case deferred
    }

    func startScanningLoop() {
        timer?.invalidate()
        let interval = currentScanInterval
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, !self.isAutoScanPaused, self.passiveScan.mode == .active else { return }
                self.refresh(origin: .automatic)
            }
        }
        timer?.tolerance = max(0.2, interval * 0.1)
    }

    /// Rebuilds the timer after an activity, power or preference change.
    func refreshScanCadence() {
        guard loadedSession == nil else { return }
        startScanningLoop()
    }

    var currentScanInterval: TimeInterval {
        let reduce = UserDefaults.standard.object(forKey: Self.backgroundScanKey) as? Bool ?? true
        return ScanCadence(
            baseInterval: refreshInterval, reduceInBackground: reduce,
            lowPowerMode: isLowPowerMode
        ).interval(isForeground: isAppActive)
    }

    var preferredScanInterfaceName: String? {
        let value = UserDefaults.standard.string(forKey: AppSettingsKey.wifiInterface.rawValue)
        return (value?.isEmpty ?? true) ? nil : value
    }

    /// Invalidates any in-flight scan; completion of the old task will no
    /// longer publish rows, errors, timestamps or the scanning flag.
    func invalidateInFlightScan() {
        scanGeneration &+= 1
        activeScanTask?.cancel()
        activeScanTask = nil
        isScanning = false
    }

    /// Switches the CoreWLAN interface the scanner uses. `nil` means "system
    /// default"; the choice is persisted where every scanner reads it. A scan
    /// already in flight is discarded and the new request starts only after it
    /// actually finishes.
    func selectScanInterface(_ name: String?) {
        let value = (name?.isEmpty ?? true) ? nil : name
        AppSettingsStore.shared.set(\.networkInterface.preferred, to: value ?? "")
        if loadedSession != nil {
            pendingInterfaceRefresh = true
            invalidateInFlightScan()
            passiveScan.cancel()
            return
        }
        if passiveScan.mode != .active {
            invalidateInFlightScan()
            pendingInterfaceRefresh = false
            passiveScan.refreshHardware()
            return
        }
        if activeScanTask != nil {
            scanGeneration &+= 1
            pendingInterfaceRefresh = true
            activeScanTask?.cancel()
            return
        }
        invalidateInFlightScan()
        pendingInterfaceRefresh = false
        startScanningLoop()
        refresh(origin: .manual)
    }

    func updateRefreshInterval(to newValue: Double) {
        guard ScanCadence.allowed.contains(newValue) else { return }
        refreshInterval = newValue
        AppSettingsStore.shared.set(\.refreshInterval, to: newValue)
        if loadedSession == nil {
            startScanningLoop()
        }
    }

    #if DEBUG
        /// Snapshot harness only: fills the table with deterministic fixtures so
        /// screenshots do not depend on Location access or the current radio.
        func seedDemoData(seed: UInt64 = DemoData.defaultSeed) {
            invalidateInFlightScan()
            pendingInterfaceRefresh = false
            passiveScan.cancel()
            isDemoSeeded = true
            DemoData.isEnabled = true
            monitor.isDemoMasked = true
            NetworkBaselineService.shared.loadDemoBaseline(knownCount: DemoData.networks().count)
            GatewayGuard.shared.applyDemoSample()
            VPNGuard.shared.applyDemoSample()
            timer?.invalidate()
            timer = nil
            loadedSession = nil
            isAutoScanPaused = true
            isLocationAuthorized = true
            let demo = DemoData.networks(seed: seed)
            persistentNetworks = Dictionary(uniqueKeysWithValues: demo.map { ($0.id, $0) })
            let connected = DemoData.connectedNetwork(in: demo)
            currentConnectedBSSID = connected?.bssid
            connectedNetwork = connected
            selectedNetworkId = connected?.id
            lastScanDate = Date()
            scanHealth = .healthy
            history = NetworkHistory()
            analysis = NetworkAnalyzer.analyze(networks: demo)
            applyFilters()
        }
    #endif

    // MARK: - Scan modes

    /// Switches how the analyzer collects networks. Passive and directed runs
    /// are on demand, so the automatic timer pauses while they are selected and
    /// resumes with active mode.
    func selectScanMode(_ mode: ScanMode) {
        guard loadedSession == nil else { return }
        if passiveScan.mode != mode {
            if passiveScan.isRunning { passiveScan.cancel() }
            passiveScan.mode = mode
        }
        invalidateInFlightScan()
        pendingInterfaceRefresh = false
        isAutoScanPaused = mode != .active
        if mode == .active {
            startScanningLoop()
            refresh(origin: .manual)
        }
    }

    /// Resumes live scanning after a manual pause or a passive/directed mode.
    func resumeAutoScan() {
        guard loadedSession == nil else { return }
        if passiveScan.mode != .active {
            selectScanMode(.active)
            return
        }
        isAutoScanPaused = false
        startScanningLoop()
        refresh(origin: .manual)
    }

    /// Merges a passive/directed capture into the same persistent list, so
    /// history, annotations and analysis keep working. The run token and mode
    /// must still match; a cancelled or superseded run is ignored.
    func ingestPassiveNetworks(_ outcome: PassiveScanViewModel.RunOutcome) {
        guard loadedSession == nil else { return }
        #if DEBUG
            guard !isDemoSeeded else { return }
        #endif
        guard outcome.mode != .active,
            outcome.mode == passiveScan.mode,
            let currentToken = passiveScan.runToken,
            outcome.token == currentToken
        else { return }
        guard !outcome.networks.isEmpty else { return }
        errorMessage = nil
        let now = Date()
        lastScanDate = now
        scanHealth = ScanHealthEvaluator.evaluate(
            networks: outcome.networks, errorMessage: nil,
            isLocationAuthorized: isLocationAuthorized)
        mergeNetworks(outcome.networks, at: now)
    }

    // MARK: - Refresh Logic (Async/Await)

    func refresh(origin: ScanRefreshOrigin = .manual) {
        #if DEBUG
            guard !isDemoSeeded else { return }
        #endif
        guard loadedSession == nil, passiveScan.mode == .active else { return }
        if origin == .automatic && isAutoScanPaused { return }
        guard activeScanTask == nil, !isScanning else { return }
        supportedChannels = SpectrumCapabilities.current()
        let generation = scanGeneration
        let context = ScanContext(interfaceName: preferredScanInterfaceName)
        isScanning = true

        activeScanTask = Task { [weak self] in
            guard let self else { return }
            do {
                let outcome = try await self.scanner.scan(context: context)
                if !Task.isCancelled {
                    self.publishActiveOutcome(outcome, generation: generation)
                }
            } catch is CancellationError {
                // Invalidated by session, mode or interface change.
            } catch {
                if !Task.isCancelled {
                    self.publishActiveFailure(error, generation: generation)
                }
            }
            self.finishScan(generation: generation)
        }
    }

    private func publishActiveOutcome(_ outcome: ScanOutcome, generation: UInt64) {
        guard scanGeneration == generation, loadedSession == nil else { return }
        #if DEBUG
            guard !isDemoSeeded else { return }
        #endif
        guard passiveScan.mode == .active else { return }
        errorMessage = nil
        currentConnectedBSSID = outcome.connectedBSSID
        lastScanDate = outcome.finishedAt
        scanHealth = ScanHealthEvaluator.evaluate(
            networks: outcome.networks, errorMessage: nil,
            isLocationAuthorized: isLocationAuthorized)
        mergeNetworks(outcome.networks, at: outcome.finishedAt)
    }

    private func publishActiveFailure(_ error: Error, generation: UInt64) {
        guard scanGeneration == generation, loadedSession == nil else { return }
        if let wifiError = error as? WiFiError {
            switch wifiError {
            case .interfaceNotFound:
                errorMessage = nil
                currentConnectedBSSID = nil
                scanHealth = .noWiFiHardware
            case .wifiPoweredOff:
                let message = String(localized: "Wi-Fi is off")
                errorMessage = message
                currentConnectedBSSID = nil
                scanHealth = .scanFailed(message)
            case .scanFailed:
                errorMessage = error.localizedDescription
                scanHealth = .scanFailed(error.localizedDescription)
            }
        } else {
            errorMessage = error.localizedDescription
            scanHealth = .scanFailed(error.localizedDescription)
        }
    }

    private func finishScan(generation: UInt64) {
        guard scanGeneration == generation else {
            // A deferred interface refresh waits for the previous scan to end.
            if pendingInterfaceRefresh, loadedSession == nil, passiveScan.mode == .active {
                pendingInterfaceRefresh = false
                isScanning = false
                activeScanTask = nil
                startScanningLoop()
                refresh(origin: .deferred)
            }
            return
        }
        isScanning = false
        activeScanTask = nil
    }

    // MARK: - Data Processing

    func mergeNetworks(_ newScan: [NetworkModel], at now: Date = Date()) {
        #if DEBUG
            // A scan that started before `--demo` must not merge the reviewer's
            // real networks into the seeded neighbourhood.
            guard !isDemoSeeded else { return }
        #endif
        let maxPoints = maxHistoryPoints()
        var updatedHistory = history

        // 1. Update Existing
        for net in newScan {
            let existing = persistentNetworks[net.id]
            let updated = observing(net: net, existing: existing, now: now)
            persistentNetworks[net.id] = updated
            updatedHistory.record(updated, maxPoints: maxPoints)
        }

        // 2. Cleanup Old
        let threshold = now.addingTimeInterval(-removeAfterInterval.rawValue)
        let keysToRemove = persistentNetworks.filter { $0.value.lastSeen ?? Date.distantPast < threshold }.map {
            $0.key
        }

        for key in keysToRemove {
            persistentNetworks.removeValue(forKey: key)
            updatedHistory.remove(key)
        }

        // Publish the whole history once per scan instead of once per network.
        history = updatedHistory

        let visible = Array(persistentNetworks.values)
        if let bssid = currentConnectedBSSID {
            // A scan can occasionally omit the connected BSSID. Keep the last
            // monitor state instead of recording a false disconnect.
            if let connected = visible.first(where: { $0.bssid == bssid }) {
                connectedNetwork = connected
                monitor.ingest(connected: connected, visible: visible)
            }
        } else {
            connectedNetwork = nil
            monitor.ingest(connected: nil, visible: visible)
        }
        // G6: the environment baseline learns this scan and reports BSSIDs it
        // has never seen. The first scan only seeds it.
        NetworkBaselineService.shared.observe(visible)

        analysis = NetworkAnalyzer.analyze(networks: Array(persistentNetworks.values))
        applyFilters()
        refreshMenuBarAlerts()
    }

    func observing(net: NetworkModel, existing: NetworkModel?, now: Date) -> NetworkModel {
        let firstSeen = existing?.firstSeen ?? now
        let count = (existing?.count ?? 0) + 1

        return NetworkModel(
            id: net.id,
            bssid: net.bssid,
            ssid: net.ssid,
            band: net.band,
            channel: net.channel,
            channelWidthMHz: net.channelWidthMHz,
            generation: net.generation,
            security: net.security,
            vendor: net.vendor,
            apName: net.apName,
            mode: net.mode,
            signal: net.signal,
            noise: net.noise,
            snr: net.snr,
            basicRates: net.basicRates,
            minBasicRate: net.minBasicRate,
            maxBasicRate: net.maxBasicRate,
            minRate: net.minRate,
            maxRate: net.maxRate,
            centerFrequency: net.centerFrequency,
            channelUtilization: net.channelUtilization,
            beaconInterval: net.beaconInterval,
            beaconRate: net.beaconRate,
            beaconAirtime: net.beaconAirtime,
            beaconMode: net.beaconMode,
            countryCode: net.countryCode,
            fastTransition: net.fastTransition,
            protectionMode: net.protectionMode,
            stations: net.stations,
            clients: net.clients,
            streams: net.streams,
            type: net.type,
            wps: net.wps,
            wpsEnabled: net.wpsEnabled,
            pmfRequired: net.pmfRequired,
            ieCount: net.ieCount,
            ieTotalLength: net.ieTotalLength,
            ratesEstimated: net.ratesEstimated,
            informationElements: net.informationElements,
            count: count,
            firstSeen: firstSeen,
            lastSeen: now
        )
    }
}
