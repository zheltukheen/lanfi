import AppKit
import Foundation
import LanFiCore

// The snapshot value, diff and JSON store live in LanFiCore so the CLI, tests
// and any future app target share one implementation. These aliases keep the
// app-side spelling unchanged.
typealias ScanSnapshotNetwork = LanFiCore.ScanSnapshotNetwork
typealias ScanSnapshot = LanFiCore.ScanSnapshot
typealias ScanSnapshotDiff = LanFiCore.ScanSnapshotDiff
typealias ScanDiffVerdict = LanFiCore.ScanDiffVerdict
typealias ScanSnapshotStore = LanFiCore.ScanSnapshotStore

// MARK: - Building a snapshot from a live scan

enum ScanSnapshotBuilder {
    static func network(from model: NetworkModel) -> ScanSnapshotNetwork {
        ScanSnapshotNetwork(
            bssid: model.bssid.uppercased(),
            ssid: model.ssid,
            band: model.band.label,
            channel: model.channel,
            widthMHz: model.channelWidthMHz,
            security: model.security,
            rssi: model.signal,
            vendor: model.vendor,
            generation: model.generation.label)
    }

    /// G5: a snapshot restored into the table. Only the metrics a snapshot
    /// stores are filled in; everything the live scan would have decoded is
    /// absent rather than invented.
    static func network(from saved: ScanSnapshotNetwork) -> NetworkModel {
        NetworkModel(
            summaryID: saved.bssid, bssid: saved.bssid, ssid: saved.ssid,
            band: band(from: saved.band), channel: saved.channel,
            widthMHz: saved.widthMHz, generation: generation(from: saved.generation),
            security: saved.security, signal: saved.rssi, vendor: saved.vendor)
    }

    static func networks(from snapshot: ScanSnapshot) -> [NetworkModel] {
        snapshot.networks.map(network(from:))
    }

    static func band(from label: String) -> WiFiBand {
        WiFiBand.allCases.first { $0.label == label } ?? .unknown
    }

    static func generation(from label: String) -> WiFiStandard {
        WiFiStandard.allCases.first { $0.label == label } ?? .unknown
    }

    static func snapshot(
        label: String, note: String = "", networks: [NetworkModel], now: Date = Date()
    ) -> ScanSnapshot {
        ScanSnapshot(
            label: label, note: note, createdAt: now,
            networks: networks.map(network(from:)).sorted { $0.id < $1.id })
    }
}

extension Notification.Name {
    /// Posted after a snapshot is saved or deleted so an open comparison window
    /// reloads instead of showing a stale list.
    static let lanFiSnapshotsChanged = Notification.Name("LanFi.snapshotsChanged")
}

@MainActor
enum ScanSnapshotActions {
    static func promptSave(networks: [NetworkModel], store: ScanSnapshotStore = .init()) {
        guard !networks.isEmpty else { return }
        let field = NSTextField(frame: NSRect(x: 0, y: 0, width: 240, height: 22))
        field.stringValue = defaultLabel()
        let alert = NSAlert()
        alert.messageText = String(localized: "Save scan snapshot")
        alert.informativeText = String(
            localized: "Snapshots are local; compare two of them later to see what changed.")
        alert.accessoryView = field
        alert.addButton(withTitle: String(localized: "Save"))
        alert.addButton(withTitle: String(localized: "Cancel"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        let name = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        let snapshot = ScanSnapshotBuilder.snapshot(
            label: name.isEmpty ? defaultLabel() : name, networks: networks)
        do {
            try store.add(snapshot)
            NotificationCenter.default.post(name: .lanFiSnapshotsChanged, object: nil)
        } catch {
            let failure = NSAlert()
            failure.messageText = String(localized: "Could not save the snapshot")
            failure.informativeText = error.localizedDescription
            failure.runModal()
        }
    }

    static func defaultLabel(now: Date = Date()) -> String {
        "Scan " + now.formatted(date: .abbreviated, time: .shortened)
    }
}
