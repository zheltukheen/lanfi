import Foundation
import LanFiCore

/// The scanner shows what is happening now, not just whether a list is empty.
enum LANScanPhase: Equatable {
    case idle
    case scanning
    case loaded(count: Int)
    case empty
    case failed(String)
}

/// The sheet that the scanner owns. A switch lookup carries the device it was
/// opened for, so a new scan in the background cannot swap the target.
enum LANScannerSheet: Identifiable, Equatable {
    case discover
    case switchLookup(LANDevice)

    var id: String {
        switch self {
        case .discover: return "discover"
        case .switchLookup(let device): return "switch-\(device.id)"
        }
    }
}

/// Pure presentation for the LAN Scanner: phase, exact selected device, the
/// current scan and the last saved scan. The current and saved results never
/// share a selection or service details.
struct LANScannerPresentation: Equatable {
    let result: LANScanResult?
    let savedResult: LANScanResult?
    let savedAt: Date?
    let isScanning: Bool
    let errorMessage: String?
    let savedError: String?
    let selectedID: String?

    var phase: LANScanPhase {
        if isScanning { return .scanning }
        if let errorMessage { return .failed(errorMessage) }
        guard let result else { return .idle }
        return result.devices.isEmpty ? .empty : .loaded(count: result.devices.count)
    }

    /// One device, matched by its stable ID. Never falls back to another row.
    var selectedDevice: LANDevice? {
        guard let result, let selectedID else { return nil }
        return result.devices.first { $0.id == selectedID }
    }

    /// The current result is older than the scan in flight or than a failure.
    var showsPreviousResult: Bool {
        result != nil && (isScanning || errorMessage != nil)
    }

    var statusText: String {
        switch phase {
        case .idle: return String(localized: "Ready")
        case .scanning: return String(localized: "Scanning…")
        case .failed: return String(localized: "Scan failed")
        case .empty: return String(localized: "No devices")
        case .loaded(let count):
            let open = result?.devices.reduce(0) { $0 + $1.openPorts.count } ?? 0
            return String(
                format: String(localized: "%lld devices · %lld open ports"),
                count, open)
        }
    }

    var scannedAtText: String? {
        guard let result else { return nil }
        return result.scannedAt.formatted(date: .abbreviated, time: .shortened)
    }

    /// Interface, subnet and the exact scan time in one line.
    var contextLine: String? {
        guard let result else { return nil }
        return String(
            format: String(localized: "Interface %@ · %@ · scanned %@"),
            result.interfaceName, result.subnet,
            result.scannedAt.formatted(date: .abbreviated, time: .shortened))
    }

    /// The saved scan is shown separately and only when it is not the same
    /// result already on screen.
    var showsSavedResult: Bool {
        guard let savedResult else { return false }
        guard let result else { return true }
        return result.scannedAt != savedResult.scannedAt || result.subnet != savedResult.subnet
    }

    var savedSummary: String? {
        guard let savedResult else { return nil }
        let savedAt = savedResult.scannedAt
        return String(
            format: String(localized: "%@ · %@ · %lld devices · saved %@"),
            savedResult.interfaceName, savedResult.subnet, savedResult.devices.count,
            savedAt.formatted(date: .abbreviated, time: .shortened))
    }
}

/// What is written to disk as the last scan, so reopening LanFi still shows
/// the previous result separately from a new scan.
struct LANScanArchive: Codable, Equatable, Sendable {
    var interfaceName: String
    var subnet: String
    var gateway: String?
    var devices: [LANDevice]
    var scannedAt: Date
    var localNetworkAccessLikelyDenied: Bool

    init(_ result: LANScanResult) {
        interfaceName = result.interfaceName
        subnet = result.subnet
        gateway = result.gateway
        devices = result.devices
        scannedAt = result.scannedAt
        localNetworkAccessLikelyDenied = result.localNetworkAccessLikelyDenied
    }

    var value: LANScanResult {
        LANScanResult(
            interfaceName: interfaceName, subnet: subnet, gateway: gateway, devices: devices,
            scannedAt: scannedAt, localNetworkAccessLikelyDenied: localNetworkAccessLikelyDenied)
    }
}
