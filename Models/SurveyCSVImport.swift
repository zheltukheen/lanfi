import Foundation

enum SurveyCSVImportError: Error, Equatable, LocalizedError {
    case empty
    case missingHeader(String)
    case row(line: Int, reason: String)

    var errorDescription: String? {
        switch self {
        case .empty:
            return String(localized: "The file is empty.")
        case .missingHeader(let name):
            return String(format: String(localized: "The CSV has no %@ column."), name)
        case .row(let line, let reason):
            return String(format: String(localized: "Line %lld: %@"), line, reason)
        }
    }
}

/// Reads the CSV that `SurveyCSVExport` writes (and a hand-edited version of
/// it) back into survey points. Columns are read by header name, so their
/// order and unknown extras do not matter; x, y and rssi are the only
/// required ones. The derived columns `snr` and `failedRequirement` are
/// skipped on purpose: SNR is `rssi - noiseDbm` and the requirement verdict
/// comes from this version's thresholds, so a value left in the file from an
/// older version must not decide anything.
enum SurveyCSVImport {
    static func parse(_ text: String) throws -> [SurveySample] {
        let rows = parseRows(text)
        guard let header = rows.first, !header.isEmpty else { throw SurveyCSVImportError.empty }
        let names = header.map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
        func index(_ name: String) -> Int? { names.firstIndex(of: name.lowercased()) }
        for required in ["x", "y", "rssi"] where index(required) == nil {
            throw SurveyCSVImportError.missingHeader(required)
        }

        var samples: [SurveySample] = []
        for (offset, row) in rows.dropFirst().enumerated() {
            let line = offset + 2
            if row.allSatisfy({ $0.trimmingCharacters(in: .whitespaces).isEmpty }) { continue }
            func value(_ name: String) -> String? {
                guard let index = index(name), index < row.count else { return nil }
                let trimmed = row[index].trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? nil : trimmed
            }
            guard let xText = value("x"), let x = Double(xText), (0...1).contains(x),
                let yText = value("y"), let y = Double(yText), (0...1).contains(y),
                let rssiText = value("rssi"), let rssi = Self.posixInt(rssiText)
            else {
                throw SurveyCSVImportError.row(
                    line: line,
                    reason: String(
                        localized:
                            "x, y and rssi must be numbers, with x and y between 0 and 1."
                    ))
            }
            let band = value("band").flatMap(WiFiBand.from(label:))
            samples.append(
                SurveySample(
                    id: UUID(),
                    x: x,
                    y: y,
                    rssi: rssi,
                    ssid: value("ssid") ?? "",
                    bssid: value("bssid") ?? "",
                    recordedAt: value("recordedAt").flatMap(date) ?? Date(),
                    latitude: value("latitude").flatMap(Self.posixDouble),
                    longitude: value("longitude").flatMap(Self.posixDouble),
                    downloadMbps: value("downloadMbps").flatMap(Self.posixDouble),
                    latencyMilliseconds: value("latencyMilliseconds").flatMap(Self.posixDouble),
                    measuredAt: value("measuredAt").flatMap(date),
                    band: band,
                    noiseDbm: value("noiseDbm").flatMap(Self.posixInt),
                    generation: value("generation").flatMap { label in
                        WiFiStandard.allCases.first { $0.label == label }
                    },
                    uploadMbps: value("uploadMbps").flatMap(Self.posixDouble),
                    responsiveness: value("responsiveness").flatMap(Self.posixDouble),
                    jitterMilliseconds: value("jitterMilliseconds").flatMap(Self.posixDouble),
                    txRateMbps: value("txRateMbps").flatMap(Self.posixDouble),
                    neighborCount: value("neighborCount").flatMap(Self.posixInt),
                    secondarySignalDbm: value("secondarySignalDbm").flatMap(Self.posixInt),
                    lossPercent: value("lossPercent").flatMap(Self.posixDouble),
                    channel: value("channel").flatMap(Self.posixInt),
                    coChannelNeighbors: value("coChannelNeighbors").flatMap(Self.posixInt),
                    channelUtilization: value("channelUtilization").flatMap(Self.posixInt)))
        }
        return samples
    }

    /// RFC 4180 rows: quoted fields, doubled quotes inside them, CRLF or LF.
    /// Iterates scalars, not Characters: CRLF is one grapheme cluster in Swift,
    /// so a Character-based parser sees neither a "\r" nor a "\n" case.
    static func parseRows(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        let scalars = Array(text.unicodeScalars)
        var index = 0
        while index < scalars.count {
            let scalar = scalars[index]
            index += 1
            if inQuotes {
                if scalar == "\"" {
                    if index < scalars.count, scalars[index] == "\"" {
                        field.append("\"")
                        index += 1
                    } else {
                        inQuotes = false
                    }
                } else {
                    field.unicodeScalars.append(scalar)
                }
                continue
            }
            switch scalar {
            case "\"":
                inQuotes = true
            case ",":
                row.append(field)
                field = ""
            case "\r":
                if index < scalars.count, scalars[index] == "\n" { index += 1 }
                row.append(field)
                field = ""
                rows.append(row)
                row = []
            case "\n":
                row.append(field)
                field = ""
                rows.append(row)
                row = []
            default:
                field.unicodeScalars.append(scalar)
            }
        }
        if !field.isEmpty || !row.isEmpty {
            row.append(field)
            rows.append(row)
        }
        return rows
    }

    static func posixDouble(_ text: String) -> Double? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let value = Double(trimmed) { return value }
        let normalized = trimmed.replacingOccurrences(of: ",", with: ".")
        return Double(normalized)
    }

    /// Spreadsheets often rewrite an integer as `-74.0` or `55.0`. Such a
    /// value keeps its integer part; anything with a real fraction is rejected
    /// instead of being silently truncated.
    static func posixInt(_ text: String) -> Int? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let value = Int(trimmed) { return value }
        guard let value = posixDouble(trimmed), value.rounded() == value,
            value >= Double(Int.min), value <= Double(Int.max)
        else { return nil }
        return Int(value)
    }

    private static func date(_ text: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        if let date = formatter.date(from: text) { return date }
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: text)
    }
}
