import Foundation
import Combine
import CoreWLAN
import LanFiCore
import AppKit
import SwiftUI
import CoreLocation
import UniformTypeIdentifiers

extension AnalyzerViewModel {
    // MARK: - Sessions

    var isSessionMode: Bool { loadedSession != nil }

    @discardableResult
    func saveSession(named name: String) -> Bool {
        guard !persistentNetworks.isEmpty else {
            presentError("There are no scan results to save yet.")
            return false
        }
        do {
            let session = try sessionStore.save(
                name: name,
                networks: persistentNetworks.values.sorted { $0.displaySSID < $1.displaySSID },
                annotations: annotations
            )
            reloadSessions()
            sessionMessage = "Saved session “\(session.displayName)”"
            return true
        } catch {
            presentError(
                String(
                    format: String(localized: "Could not save the session: %@"),
                    error.localizedDescription),
                title: String(localized: "Could not save the session"))
            return false
        }
    }

    /// Loads an archive without touching the live annotation store. The
    /// session keeps a separate working copy; edits stay in memory until the
    /// user saves them explicitly.
    func loadSession(_ session: ScanSession) {
        timer?.invalidate()
        timer = nil
        invalidateInFlightScan()
        pendingInterfaceRefresh = false
        passiveScan.cancel()
        errorMessage = nil
        scanHealth = .healthy
        currentConnectedBSSID = nil
        connectedNetwork = nil
        loadedSession = session
        persistentNetworks = Dictionary(uniqueKeysWithValues: session.networks.map { ($0.id, $0) })
        archiveAnnotations = session.annotations
        savedArchiveAnnotations = session.annotations
        annotations = archiveAnnotations
        history = NetworkHistory()
        selectedNetworkId = nil
        lastScanDate = session.createdAt
        analysis = NetworkAnalyzer.analyze(networks: session.networks)
        sessionMessage = "Session “\(session.displayName)” · \(session.networkCount) networks"
        applyFilters()
        refreshMenuBarAlerts()
    }

    /// Opens a session only when the current archive has no unsaved edits, or
    /// after the user chooses to save or discard them.
    func requestLoadSession(_ session: ScanSession) {
        guard isSessionMode, hasUnsavedAnnotationEdits else {
            loadSession(session)
            return
        }
        switch archiveLeaveChoice() {
        case .cancel:
            return
        case .save:
            guard saveSessionAnnotations() else { return }
            loadSession(session)
        case .discard:
            loadSession(session)
        }
    }

    @discardableResult
    func saveSessionAnnotations() -> Bool {
        guard let session = loadedSession else { return false }
        do {
            let updated = try sessionStore.update(session, annotations: archiveAnnotations)
            loadedSession = updated
            savedArchiveAnnotations = archiveAnnotations
            reloadSessions()
            sessionMessage = "Saved session “\(updated.displayName)”"
            return true
        } catch {
            presentError(
                String(
                    format: String(localized: "Could not save the session: %@"),
                    error.localizedDescription),
                title: String(localized: "Could not save the session"))
            return false
        }
    }

    /// Prompts when the archive has unsaved annotation edits, then returns to
    /// live scanning. The live annotations are restored from their own store.
    func requestResumeLiveScan() {
        guard isSessionMode else { return }
        if hasUnsavedAnnotationEdits {
            switch archiveLeaveChoice() {
            case .cancel:
                return
            case .save:
                guard saveSessionAnnotations() else { return }
                resumeLiveScan()
            case .discard:
                resumeLiveScan()
            }
        } else {
            resumeLiveScan()
        }
    }

    func resumeLiveScan() {
        guard loadedSession != nil else { return }
        let deferredRefresh = pendingInterfaceRefresh
        invalidateInFlightScan()
        pendingInterfaceRefresh = false
        passiveScan.cancel()
        loadedSession = nil
        sessionMessage = nil
        errorMessage = nil
        scanHealth = .healthy
        currentConnectedBSSID = nil
        connectedNetwork = nil
        lastScanDate = nil
        archiveAnnotations = [:]
        savedArchiveAnnotations = [:]
        annotations = annotationStore.annotations
        persistentNetworks.removeAll()
        history = NetworkHistory()
        analysis = .empty
        applyFilters()
        startScanningLoop()
        refresh(origin: deferredRefresh ? .deferred : .manual)
    }

    private func archiveLeaveChoice() -> SessionExitChoice {
        let alert = NSAlert()
        alert.messageText = String(localized: "Save scan session")
        alert.informativeText = String(
            localized: "Your edits to this session snapshot are not saved yet.")
        alert.addButton(withTitle: String(localized: "Save to Session"))
        alert.addButton(withTitle: String(localized: "Discard"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        switch alert.runModal() {
        case .alertFirstButtonReturn: return .save
        case .alertSecondButtonReturn: return .discard
        default: return .cancel
        }
    }

    func reloadSessions() {
        let listed = sessionStore.list()
        sessions = listed.sessions
        unreadSessionCount = listed.unreadCount
    }

    func deleteSession(_ session: ScanSession) {
        do {
            try sessionStore.delete(session)
            reloadSessions()
        } catch {
            presentError(
                String(
                    format: String(localized: "Could not delete the session: %@"),
                    error.localizedDescription),
                title: String(localized: "Could not delete the session"))
        }
    }

    func promptSaveSession() {
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 22))
        field.stringValue = "Scan \(Date().formatted(date: .abbreviated, time: .shortened))"
        let alert = NSAlert()
        alert.messageText = String(localized: "Save scan session")
        alert.informativeText = String(
            localized: "Sessions are stored locally and can be reopened without scanning.")
        alert.accessoryView = field
        alert.addButton(withTitle: String(localized: "Save"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        if alert.runModal() == .alertFirstButtonReturn {
            _ = saveSession(named: field.stringValue)
        }
    }

    func promptOpenSession() {
        reloadSessions()
        guard !sessions.isEmpty else {
            if unreadSessionCount > 0 {
                presentError(
                    String(
                        format: String(localized: "%lld session files could not be read."),
                        unreadSessionCount),
                    title: String(localized: "Could not read saved sessions"))
            } else {
                presentError("No saved sessions yet. Use Data → Save Session first.")
            }
            return
        }

        let popup = NSPopUpButton(frame: NSRect(x: 0, y: 0, width: 320, height: 26), pullsDown: false)
        for session in sessions {
            popup.addItem(withTitle: "\(session.displayName) · \(session.networkCount) networks")
        }
        let alert = NSAlert()
        alert.messageText = String(localized: "Open scan session")
        var info = String(localized: "Live scanning pauses while a saved session is open.")
        if unreadSessionCount > 0 {
            info +=
                "\n"
                + String(
                    format: String(localized: "%lld session files could not be read."),
                    unreadSessionCount)
        }
        alert.informativeText = info
        alert.accessoryView = popup
        alert.addButton(withTitle: String(localized: "Open"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        if alert.runModal() == .alertFirstButtonReturn {
            let index = popup.indexOfSelectedItem
            guard sessions.indices.contains(index) else { return }
            requestLoadSession(sessions[index])
        }
    }

    // 1. Вычисляемое свойство для выбранной сети (нужно для Инспектора)
    var selectedNetwork: NetworkModel? {
        guard let selectedNetworkId else { return nil }
        return networks.first { $0.id == selectedNetworkId }
    }

    var filterColumns: [FilterColumn] {
        columnDefinitions
            .sorted { $0.order < $1.order }
            .filter { $0.isVisible && $0.id != ColumnId.networkName.rawValue }
            .map { def in
                FilterColumn(
                    id: def.id,
                    title: def.displayTitle,
                    systemImage: filterIcon(for: def.id)
                )
            }
    }

    func filterIcon(for id: String) -> String {
        guard let column = ColumnId(rawValue: id) else { return "line.3.horizontal.decrease.circle" }
        switch column {
        case .band: return "antenna.radiowaves.left.and.right"
        case .channel: return "waveform.path.ecg"
        case .channelWidth: return "arrow.left.and.right"
        case .security: return "lock.shield"
        case .mode: return "dot.radiowaves.left.and.right"
        case .generation: return "sparkles"
        case .bssid, .apName: return "antenna.radiowaves.left.and.right"
        case .vendor: return "building.2"
        case .countryCode: return "globe"
        default: return "line.3.horizontal.decrease.circle"
        }
    }

    func sidebarOptions(for filter: FilterColumn) -> [(value: String, count: Int)] {
        let source = baseFilteredNetworks
        var counts: [String: Int] = [:]
        for net in source {
            counts[textForColumn(id: filter.id, net: net), default: 0] += 1
        }
        return counts.keys
            .sorted { lhs, rhs in
                let lc = counts[lhs, default: 0]
                let rc = counts[rhs, default: 0]
                if lc != rc { return lc > rc }
                return lhs.localizedCaseInsensitiveCompare(rhs) == .orderedAscending
            }
            .map { (value: $0, count: counts[$0, default: 0]) }
    }

    func filterSelection(for filter: FilterColumn) -> Set<String> {
        quickFilters[filter.id] ?? []
    }

    func setFilterSelection(_ values: Set<String>, for filter: FilterColumn) {
        if values.isEmpty {
            quickFilters.removeValue(forKey: filter.id)
        } else {
            quickFilters[filter.id] = values
        }
        requestFilterUpdate()
    }

    var totalNetworkCount: Int { persistentNetworks.count }

    var hasActiveFilters: Bool {
        !searchText.isEmpty
            || !filterBand24 || !filterBand5 || !filterBand6 || !filterOther || !filterWiFi7
            || minSignalThreshold > -100
            || !quickFilters.isEmpty
            || activeFilterId != nil
            || !filterQueryText.isEmpty
    }

    func clearAllFilters() {
        searchText = ""
        filterBand24 = true
        filterBand5 = true
        filterBand6 = true
        filterOther = true
        filterWiFi7 = true
        minSignalThreshold = -100
        filterQueryText = ""
        clearQuickFilters()
    }

    func clearQuickFilters() {
        quickFilters.removeAll()
        activeFilterId = nil
    }

    // 2. Методы управления столбцами (нужны для ColumnSettingsView)
    func resetColumnsToDefault() {
        columnDefinitions = ColumnDefinition.defaults
        saveColumnSettings()
    }

    func applyColumnProfile(_ profile: ColumnProfile) {
        columnDefinitions = normalizeColumnDefinitions(profile.columns)
        saveColumnSettings()
        objectWillChange.send()
    }

    func saveCurrentColumnsAsProfile(named name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let index = columnProfiles.firstIndex(where: { $0.name.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            columnProfiles[index].columns = columnDefinitions
        } else {
            columnProfiles.append(.new(name: trimmed, columns: columnDefinitions))
        }
        columnProfileStore.save(columnProfiles)
    }

    func deleteColumnProfile(_ profile: ColumnProfile) {
        columnProfiles.removeAll { $0.id == profile.id }
        columnProfileStore.save(columnProfiles)
    }

    func promptSaveColumnProfile() {
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 260, height: 22))
        field.stringValue = "My layout"
        let alert = NSAlert()
        alert.messageText = String(localized: "Save column profile")
        alert.informativeText = String(
            localized: "Store the current column order, widths and visibility.")
        alert.accessoryView = field
        alert.addButton(withTitle: String(localized: "Save"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        if alert.runModal() == .alertFirstButtonReturn {
            saveCurrentColumnsAsProfile(named: field.stringValue)
        }
    }

    // 3. Публичные методы для геолокации (нужны для кнопок в UI)
    // Чтобы не обращаться к приватному locationManager из View
    /// Hides the identifier banner for the current session; the next scan with
    /// redacted identifiers brings it back.
    func dismissScanHealth() {
        scanHealth = .healthy
    }

    func requestLocationAuthorization() {
        access.request()
    }

    func openSystemLocationSettings() {
        access.openSystemSettings()
    }
}
