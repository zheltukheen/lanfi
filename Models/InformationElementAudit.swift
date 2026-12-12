import Foundation
import LanFiCore

/// Counts what the element walk actually did, so the UI can say "decoded 12 of
/// 14 elements" instead of pretending a fixed checklist ran.
///
/// An element this build has no decoder for keeps its raw bytes and is named
/// `Element <id>`. That is a coverage gap, not a fault: the standard tells a
/// receiver to ignore elements it does not know. Only structural damage and
/// conflicting copies of a single-slot element are defects.
enum InformationElementAudit {
    /// Elements that may appear more than once in a beacon without saying
    /// anything is wrong. Vendor specific is legitimately repeated (WMM, WPS,
    /// Hotspot 2.0 and more); the fragment element carries bodies over 255
    /// octets.
    static let repeatableIds: Set<Int> = [221, 242]

    /// Elements the beacon body gives one slot. Two copies with different
    /// bytes leave clients to pick, and the standard does not say which wins.
    static let singleSlotIds: Set<Int> = [0, 3, 48, 61, 191]

    struct Summary: Equatable {
        let total: Int
        let decoded: Int
        let unknownIds: [Int]
        let vendorSpecificCount: Int
        let conflictingIds: [Int]

        var hasGap: Bool { !unknownIds.isEmpty }
        var hasDefect: Bool { !conflictingIds.isEmpty }

        var valueText: String {
            String(
                format: String(localized: "Decoded %lld of %lld elements"),
                decoded, total)
        }

        var detailText: String? {
            var parts: [String] = []
            if !unknownIds.isEmpty {
                parts.append(
                    String(
                        format: String(localized: "No decoder for element %@"),
                        unknownIds.map(String.init).joined(separator: ", ")))
            }
            if !conflictingIds.isEmpty {
                parts.append(
                    String(
                        format: String(localized: "Conflicting copies of element %@"),
                        conflictingIds.map(String.init).joined(separator: ", ")))
            }
            if vendorSpecificCount > 0 {
                parts.append(
                    String(
                        format: String(localized: "%lld vendor-specific elements"),
                        vendorSpecificCount))
            }
            return parts.isEmpty ? nil : parts.joined(separator: " · ")
        }
    }

    static func summary(for elements: [InformationElement]) -> Summary {
        guard !elements.isEmpty else {
            return Summary(
                total: 0, decoded: 0, unknownIds: [], vendorSpecificCount: 0,
                conflictingIds: [])
        }

        var unknownIds: [Int] = []
        var decoded = 0
        var vendorSpecific = 0
        var firstPayload: [Int: String] = [:]
        var conflicting: Set<Int> = []

        for element in elements {
            // The parser names an element it cannot decode "Element <id>" and
            // keeps the raw bytes, so this test never hides real data.
            if element.name.hasPrefix("Element ") {
                if !unknownIds.contains(element.elementId) {
                    unknownIds.append(element.elementId)
                }
            } else {
                decoded += 1
            }
            if element.elementId == 221 { vendorSpecific += 1 }

            guard singleSlotIds.contains(element.elementId) else { continue }
            if let seen = firstPayload[element.elementId] {
                if seen != element.rawHex { conflicting.insert(element.elementId) }
            } else {
                firstPayload[element.elementId] = element.rawHex
            }
        }

        return Summary(
            total: elements.count,
            decoded: decoded,
            unknownIds: unknownIds.sorted(),
            vendorSpecificCount: vendorSpecific,
            conflictingIds: conflicting.sorted()
        )
    }
}
