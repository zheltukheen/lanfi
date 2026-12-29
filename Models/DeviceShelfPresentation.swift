import Foundation

/// Saved/unsaved state of the shelf file. A failed write is never reported as
/// saved, and the message says which file operation failed.
enum DeviceShelfSaveState: Equatable {
    case saved
    case unsaved
    case failed(String)
}

/// One visible result of a shelf action, shown as a banner until dismissed.
struct DeviceShelfNotice: Identifiable, Equatable {
    enum Tone: Equatable {
        case info, success, error
    }

    let id = UUID()
    let text: String
    let tone: Tone
}

/// Finds the shelf entry for a scanned device by the same identity the merger
/// uses: MAC first, then the `ip:` fallback. A device that is not on the shelf
/// is never replaced by a different one.
enum DeviceShelfTransition {
    static func targetID(for device: LANDevice, in devices: [ShelfDevice]) -> String? {
        let id = DeviceShelfMerger.deviceID(mac: device.mac, ip: device.ip)
        if devices.contains(where: { $0.id == id }) { return id }
        if let mac = device.mac, !mac.isEmpty {
            let key = mac.uppercased()
            return devices.first { $0.mac?.uppercased() == key }?.id
        }
        return devices.first { $0.mac == nil && $0.ip == device.ip }?.id
    }
}

/// Export formats and the outcome of writing them. The view only reports the
/// message that this returns; it never ignores a failed write.
enum DeviceShelfExportFormat: Equatable {
    case csv
    case json
    case labelsPDF
    case labelPNG(id: String)
}

struct DeviceShelfExportResult: Equatable {
    let succeeded: Bool
    let message: String
}
