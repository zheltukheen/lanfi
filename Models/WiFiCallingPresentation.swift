import Foundation
import LanFiCore

/// Explains exactly what is missing from a custom carrier or a broken preset
/// instead of only disabling the Check button.
enum WiFiCallingCarrierValidation {
    static func customProblem(mcc: String, mnc: String) -> String? {
        let mcc = mcc.trimmingCharacters(in: .whitespaces)
        let mnc = mnc.trimmingCharacters(in: .whitespaces)
        if mcc.isEmpty || mnc.isEmpty {
            return String(localized: "Enter a 3-digit MCC and a 2- or 3-digit MNC.")
        }
        if mcc.count != 3 || !mcc.allSatisfy(\.isNumber) {
            return String(localized: "MCC must be three digits.")
        }
        if mnc.count < 2 || mnc.count > 3 || !mnc.allSatisfy(\.isNumber) {
            return String(localized: "MNC must be two or three digits.")
        }
        return nil
    }
}

enum WiFiCallingOutcomeTone: Equatable, Sendable {
    case neutral
    case good
    case warning
    case bad
}

struct WiFiCallingResultPresentation: Equatable, Sendable {
    let carrier: WiFiCallingCarrier?
    let checkedAt: Date?
    let results: [WiFiCallingDNSResult]

    /// Rebuilt at display time so a custom carrier name follows a language
    /// change instead of keeping the translation from the check time.
    var carrierDisplayLabel: String? {
        guard let carrier else { return nil }
        let name = carrier.country == "—" ? String(localized: "Custom carrier") : carrier.name
        return "\(name) · \(carrier.country) \(carrier.mcc)/\(carrier.mnc)"
    }

    var resolvedCount: Int { results.filter { $0.status == .resolved }.count }
    var emptyCount: Int { results.filter { $0.status == .empty }.count }
    var timedOutCount: Int { results.filter { $0.status == .timedOut }.count }
    var failedCount: Int {
        results.filter { $0.status == .failed || $0.status == .timedOut }.count
    }

    var allResolved: Bool {
        !results.isEmpty && resolvedCount == results.count
    }

    var anyResolved: Bool { resolvedCount > 0 }

    var tone: WiFiCallingOutcomeTone {
        if results.isEmpty { return .warning }
        if allResolved { return .good }
        if anyResolved { return .warning }
        if timedOutCount > 0 { return .warning }
        return .bad
    }

    var summary: String {
        if results.isEmpty {
            return String(localized: "The check returned no resolver results.")
        }
        if anyResolved {
            return String(
                format: String(localized: "%lld of %lld ePDG names resolved."),
                resolvedCount, results.count)
        }
        if timedOutCount > 0 {
            return String(
                format: String(localized: "No ePDG name resolved: %lld lookups timed out."),
                timedOutCount)
        }
        if emptyCount > 0 {
            return String(localized: "No ePDG name resolved: the names returned no addresses.")
        }
        return String(localized: "No ePDG name resolved on this network.")
    }

    func statusLabel(for result: WiFiCallingDNSResult) -> String {
        switch result.status {
        case .resolved: return String(localized: "Resolved")
        case .empty: return String(localized: "No addresses")
        case .timedOut: return String(localized: "Timed out")
        case .failed: return String(localized: "Failed")
        }
    }

    func statusTone(for result: WiFiCallingDNSResult) -> WiFiCallingOutcomeTone {
        switch result.status {
        case .resolved: return .good
        case .empty: return .warning
        case .timedOut: return .warning
        case .failed: return .bad
        }
    }
}

struct WiFiCallingCopyDocument: Equatable, Sendable {
    let lines: [String]
    var text: String { lines.joined(separator: "\n") }
    var lineCount: Int { lines.count }
}

enum WiFiCallingCopy {
    static func document(for presentation: WiFiCallingResultPresentation) -> WiFiCallingCopyDocument {
        var lines = ["LanFi Wi-Fi Calling check", ""]
        if let carrier = presentation.carrier {
            lines.append("Carrier: \(presentation.carrierDisplayLabel ?? carrier.label)")
            lines.append("MCC: \(carrier.mcc) · MNC: \(carrier.mnc)")
        }
        lines.append("Checked: \(WhoisGeoIPCopy.timestamp(presentation.checkedAt))")
        lines.append("Outcome: \(presentation.summary)")
        lines.append("")
        for result in presentation.results {
            let value: String
            switch result.status {
            case .resolved: value = result.addresses.joined(separator: ", ")
            case .empty: value = String(localized: "No addresses")
            case .timedOut: value = result.error ?? String(localized: "Timed out")
            case .failed: value = result.error ?? String(localized: "Failed")
            }
            lines.append(
                "\(result.host)\t\(presentation.statusLabel(for: result))\t\(result.elapsedMilliseconds) ms\t\(value)"
            )
        }
        return WiFiCallingCopyDocument(lines: lines)
    }
}
