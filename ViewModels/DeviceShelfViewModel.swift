import Foundation
import LanFiCore

/// Owns the persistent device inventory: merges scans, filters the shelf,
/// keeps the user's names/favourites and produces exports.
final class DeviceShelfViewModel: ObservableObject {
    enum Filter: String, CaseIterable, Identifiable {
        case all, online, favourites, risky, warranty

        var id: String { rawValue }

        var title: String {
            switch self {
            case .all: return String(localized: "All")
            case .online: return String(localized: "Online")
            case .favourites: return String(localized: "Favourites")
            case .risky: return String(localized: "Risks")
            case .warranty: return String(localized: "Warranty")
            }
        }

        var icon: String {
            switch self {
            case .all: return "square.grid.2x2"
            case .online: return "bolt.horizontal.circle"
            case .favourites: return "star"
            case .risky: return "exclamationmark.shield"
            case .warranty: return "calendar.badge.exclamationmark"
            }
        }
    }

    @Published private(set) var devices: [ShelfDevice] = []
    @Published var searchText = "" { didSet { reconcileSelection() } }
    @Published var filter: Filter = .all { didSet { reconcileSelection() } }
    @Published var selectedID: String?
    @Published private(set) var lastScanSubnet: String?
    @Published private(set) var lastMergedAt: Date?
    @Published private(set) var saveState: DeviceShelfSaveState = .saved
    @Published var notice: DeviceShelfNotice?

    private let store: DeviceShelfStore

    init(store: DeviceShelfStore = DeviceShelfStore()) {
        self.store = store
        devices = store.load()
        backfillAssetTags()
        selectedID = devices.first?.id
    }

    var filteredDevices: [ShelfDevice] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return devices.filter { device in
            switch filter {
            case .all: break
            case .online: if !device.isOnline { return false }
            case .favourites: if !device.isFavourite { return false }
            case .risky: if !device.hasMeaningfulRisk { return false }
            case .warranty: if !device.warranty.needsAttention { return false }
            }
            guard !query.isEmpty else { return true }
            var parts: [String] = [device.displayName, device.ip, device.category.title]
            for value in [
                device.hostname, device.mac, device.vendor, device.manufacturer,
                device.model, device.role, device.assetTag, device.serialNumber,
                device.location,
            ] {
                if let value, !value.isEmpty { parts.append(value) }
            }
            parts.append(device.serviceLabels.joined(separator: " "))
            let haystack = parts.joined(separator: " ").lowercased()
            return haystack.contains(query)
        }
    }

    /// The inspector never shows a row hidden by the current filter.
    var selectedDevice: ShelfDevice? {
        guard let selectedID else { return nil }
        return filteredDevices.first { $0.id == selectedID }
    }

    /// Keeps selection inside the visible list after a filter or search change.
    func reconcileSelection() {
        let visible = filteredDevices
        if let selectedID, visible.contains(where: { $0.id == selectedID }) { return }
        selectedID = visible.first?.id
    }

    func markDraftUnsaved() {
        if saveState == .saved { saveState = .unsaved }
    }

    func dismissNotice() { notice = nil }

    @discardableResult
    private func persist() -> Bool {
        if let error = store.save(devices) {
            saveState = .failed(error)
            return false
        }
        saveState = .saved
        return true
    }

    /// Selects the saved shelf entry for a scanned device and resets the
    /// filter so the row is visible. A missing entry gets an explicit notice.
    @discardableResult
    func reveal(_ device: LANDevice) -> Bool {
        guard let id = DeviceShelfTransition.targetID(for: device, in: devices) else {
            notice = DeviceShelfNotice(
                text: String(
                    format: String(localized: "%@ is not on the shelf yet. Run a scan to add it."),
                    device.displayName),
                tone: .error)
            return false
        }
        filter = .all
        searchText = ""
        selectedID = id
        return true
    }

    /// Opens a `lanfi://device/<tag>` link. A tag that is not on this shelf
    /// says so instead of silently staying on another device.
    @discardableResult
    func reveal(assetTag: String) -> Bool {
        if let device = device(assetTag: assetTag) {
            filter = .all
            searchText = ""
            selectedID = device.id
            return true
        }
        notice = DeviceShelfNotice(
            text: String(
                format: String(localized: "No device on this shelf has the asset tag %@."),
                assetTag),
            tone: .error)
        return false
    }

    var onlineCount: Int { devices.filter(\.isOnline).count }
    var favouriteCount: Int { devices.filter(\.isFavourite).count }
    var riskyDeviceCount: Int {
        devices.filter(\.hasMeaningfulRisk).count
    }
    /// Warranties that expire soon or already have.
    var warrantyAttentionCount: Int {
        devices.filter { $0.warranty.needsAttention }.count
    }

    func device(id: String) -> ShelfDevice? { devices.first { $0.id == id } }

    func device(assetTag: String) -> ShelfDevice? {
        let tag = assetTag.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        return devices.first { $0.assetTag?.uppercased() == tag }
    }

    /// Shelves written before the asset register existed need a stable tag so a
    /// printed label keeps resolving to the same device.
    private func backfillAssetTags() {
        var changed = false
        for index in devices.indices where devices[index].assetTag == nil {
            devices[index].assetTag = DeviceShelfAsset.newTag()
            changed = true
        }
        if changed { persist() }
    }

    // MARK: - Scanning

    func merge(_ scan: LANScanResult) {
        devices = DeviceShelfMerger.merge(devices, scan: scan)
        lastScanSubnet = scan.subnet
        lastMergedAt = scan.scannedAt
        if !persist() {
            notice = DeviceShelfNotice(
                text: String(
                    format: String(localized: "Could not save the shelf: %@"),
                    lastStoreError),
                tone: .error)
        }
        reconcileSelection()
    }

    private var lastStoreError: String {
        if case .failed(let message) = saveState { return message }
        return String(localized: "The shelf file could not be written.")
    }

    func reload() {
        devices = store.load()
        backfillAssetTags()
        if selectedID == nil { selectedID = devices.first?.id }
    }

    // MARK: - Editing

    func toggleFavourite(_ id: String) {
        update(id) { $0.isFavourite.toggle() }
    }

    func setAlias(_ alias: String, for id: String) {
        let trimmed = alias.trimmingCharacters(in: .whitespacesAndNewlines)
        update(id) { $0.alias = trimmed.isEmpty ? nil : trimmed }
    }

    func setNotes(_ notes: String, for id: String) {
        update(id) { $0.notes = notes.isEmpty ? nil : notes }
    }

    func setCategory(_ category: DeviceCategory, for id: String) {
        update(id) { $0.category = category }
    }

    func setSerial(_ serial: String, for id: String) {
        let trimmed = serial.trimmingCharacters(in: .whitespacesAndNewlines)
        update(id) { $0.serialNumber = trimmed.isEmpty ? nil : trimmed }
    }

    func setLocation(_ location: String, for id: String) {
        let trimmed = location.trimmingCharacters(in: .whitespacesAndNewlines)
        update(id) { $0.location = trimmed.isEmpty ? nil : trimmed }
    }

    func setPurchaseDate(_ date: Date?, for id: String) {
        update(id) { $0.purchaseDate = date }
    }

    func setWarrantyEnd(_ date: Date?, for id: String) {
        update(id) { $0.warrantyEnd = date }
    }

    func forget(_ id: String) {
        devices.removeAll { $0.id == id }
        if selectedID == id { selectedID = filteredDevices.first?.id }
        if !persist() {
            notice = DeviceShelfNotice(
                text: String(
                    format: String(localized: "Could not save the shelf: %@"),
                    lastStoreError),
                tone: .error)
        }
    }

    func clearAll() {
        devices.removeAll()
        selectedID = nil
        lastScanSubnet = nil
        lastMergedAt = nil
        if !persist() {
            notice = DeviceShelfNotice(
                text: String(
                    format: String(localized: "Could not save the shelf: %@"),
                    lastStoreError),
                tone: .error)
        }
    }

    private func update(_ id: String, _ change: (inout ShelfDevice) -> Void) {
        guard let index = devices.firstIndex(where: { $0.id == id }) else { return }
        change(&devices[index])
        if !persist() {
            notice = DeviceShelfNotice(
                text: String(
                    format: String(localized: "Could not save the shelf: %@"),
                    lastStoreError),
                tone: .error)
        }
    }

    // MARK: - Export

    /// Writes one export and returns the exact result for the banner. A failed
    /// write is reported, never swallowed.
    func saveExport(_ format: DeviceShelfExportFormat, to url: URL) -> DeviceShelfExportResult {
        let data: Data
        switch format {
        case .csv:
            data = Data(csv.utf8)
        case .json:
            data = Data(json.utf8)
        case .labelsPDF:
            guard !devices.isEmpty else {
                return exportFailure(
                    String(localized: "There are no devices to export labels for."))
            }
            let pdf = DeviceLabelPDF.data(for: devices)
            guard !pdf.isEmpty else {
                return exportFailure(String(localized: "Could not create the label PDF."))
            }
            data = pdf
        case .labelPNG(let id):
            guard let device = device(id: id), let tag = device.assetTag,
                let png = DeviceLabelPDF.png(for: tag)
            else {
                return exportFailure(String(localized: "Could not create the label image."))
            }
            data = png
        }
        do {
            try data.write(to: url, options: .atomic)
            let result = DeviceShelfExportResult(
                succeeded: true,
                message: String(format: String(localized: "Saved %@"), url.lastPathComponent))
            notice = DeviceShelfNotice(text: result.message, tone: .success)
            return result
        } catch {
            let result = exportFailure(
                String(
                    format: String(localized: "Could not write %@: %@"),
                    url.lastPathComponent, error.localizedDescription))
            return result
        }
    }

    private func exportFailure(_ message: String) -> DeviceShelfExportResult {
        notice = DeviceShelfNotice(text: message, tone: .error)
        return DeviceShelfExportResult(succeeded: false, message: message)
    }

    var csv: String {
        var rows = [Self.csvHeader]
        for device in devices {
            rows.append(csvFields(for: device).map(Self.escape).joined(separator: ","))
        }
        return rows.joined(separator: "\n") + "\n"
    }

    private static let csvHeader =
        "name,ip,mac,vendor,manufacturer,model,version,role,services,category,online,open_ports,availability_percent,first_seen,last_seen,favourite,notes,asset_tag,serial_number,location,purchase_date,warranty_end,warranty_status"

    /// Appending one field at a time keeps this inside the type checker's budget.
    private func csvFields(for device: ShelfDevice) -> [String] {
        var fields: [String] = []
        fields.append(device.displayName)
        fields.append(device.ip)
        fields.append(device.mac ?? "")
        fields.append(device.vendor ?? "")
        fields.append(device.manufacturer ?? "")
        fields.append(device.model ?? "")
        fields.append(device.version ?? "")
        fields.append(device.role ?? "")
        fields.append(device.serviceLabels.joined(separator: " "))
        fields.append(device.category.title)
        fields.append(device.isOnline ? "yes" : "no")
        fields.append(device.openPorts.map(String.init).joined(separator: " "))
        fields.append(device.availabilityPercent.map { String(format: "%.1f", $0) } ?? "")
        fields.append(ISOTime.string(from: device.firstSeen))
        fields.append(ISOTime.string(from: device.lastSeen))
        fields.append(device.isFavourite ? "yes" : "no")
        fields.append(device.notes ?? "")
        fields.append(device.assetTag ?? "")
        fields.append(device.serialNumber ?? "")
        fields.append(device.location ?? "")
        fields.append(device.purchaseDate.map { Self.day.string(from: $0) } ?? "")
        fields.append(device.warrantyEnd.map { Self.day.string(from: $0) } ?? "")
        fields.append(device.warranty.isKnown ? device.warranty.title : "")
        return fields
    }

    private func jsonRow(for device: ShelfDevice) -> [String: Any] {
        var row = device.jsonRow(day: Self.day)
        if let notes = device.notes { row["notes"] = notes }
        return row
    }

    var json: String {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let rows: [[String: Any]] = devices.map(jsonRow(for:))
        guard
            let data = try? JSONSerialization.data(
                withJSONObject: ["devices": rows], options: [.prettyPrinted, .sortedKeys]),
            let text = String(data: data, encoding: .utf8)
        else { return "{\"devices\":[]}" }
        return text
    }

    static let day: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    private static func escape(_ value: String) -> String {
        guard value.contains(where: { $0 == "," || $0 == "\"" || $0.isNewline }) else {
            return value
        }
        return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}
