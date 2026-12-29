import Foundation

/// One probe row with a stable ID: the same probe id from another server is a
/// different observation and must not keep the old selection.
struct NATProbeRow: Identifiable, Equatable {
    let probe: NATProbe

    var id: String { "\(probe.id)|\(probe.server.label)" }
}

/// What the probes actually established. Missing answers stay separate from a
/// complete result; nothing here is a verdict about network safety.
enum NATReportCoverage: Equatable {
    case complete
    case partial
    case unavailable
}

enum NATCopyScope: Equatable {
    case report
    case probes
    case selected(String?)
}

struct NATReportPresentation: Equatable {
    let report: NATReport?
    let isRunning: Bool
    let errorMessage: String?
    let selectedProbeID: String?

    var probeRows: [NATProbeRow] {
        (report?.probes ?? []).map(NATProbeRow.init(probe:))
    }

    var selectedRowID: String? {
        guard let selectedProbeID else { return nil }
        return probeRows.contains(where: { $0.id == selectedProbeID }) ? selectedProbeID : nil
    }

    var selectedProbe: NATProbe? {
        guard let selectedRowID else { return nil }
        return probeRows.first(where: { $0.id == selectedRowID })?.probe
    }

    var answeredCount: Int { report?.answeredProbes.count ?? 0 }
    var totalCount: Int { report?.probes.count ?? 0 }
    var unavailableCount: Int { max(totalCount - answeredCount, 0) }

    var coverage: NATReportCoverage? {
        guard report != nil else { return nil }
        if answeredCount == 0 { return .unavailable }
        if answeredCount < totalCount { return .partial }
        return .complete
    }

    var coverageText: String {
        guard report != nil else { return "—" }
        return String(
            format: String(localized: "Answered %lld of %lld probes"),
            answeredCount, totalCount)
    }

    var coverageNote: String {
        switch coverage {
        case .complete:
            return String(
                localized:
                    "Every probe answered, so the public endpoint and mapping were observed for this socket."
            )
        case .partial:
            return String(
                localized:
                    "Only some probes answered; the missing answers leave the public endpoint or mapping uncertain."
            )
        case .unavailable:
            return String(
                localized:
                    "No probe answered; the public endpoint and mapping are unknown. UDP may be blocked."
            )
        case nil:
            return ""
        }
    }

    var externalEndpointText: String {
        report?.externalEndpoint?.label ?? String(localized: "Unknown (no reply)")
    }

    var mapping: NATMappingBehaviour { report?.mapping ?? .unknown }
    var mappingText: String { mapping.label }
    var filteringText: String { report?.filtering.label ?? "—" }

    var portPreservedText: String {
        guard let report else { return "—" }
        guard report.externalEndpoint != nil else { return String(localized: "Unknown") }
        return report.portPreserved ? String(localized: "Yes") : String(localized: "No")
    }

    var filteringNote: String {
        String(
            localized:
                "Filtering is not probed: it needs an inbound UDP packet from a peer."
        )
    }

    var observationNote: String {
        String(
            localized:
                "This describes only how the router mapped UDP for these probes; it does not rate network security."
        )
    }

    var verdictTitle: String { report?.verdict.title ?? "—" }
    var verdictDetail: String { report?.verdict.detail ?? "" }

    static func copyText(
        report: NATReport, selectedProbeID: String?, scope: NATCopyScope
    ) -> String {
        let rows = report.probes.map(NATProbeRow.init(probe:))
        let probeLines = rows.map { row in
            let probe = row.probe
            let time = probe.milliseconds.map { "\($0) ms" } ?? "—"
            return "\(probe.server.label)\t\(probe.answerText)\t\(time)"
        }
        switch scope {
        case .selected(let id):
            guard let id, let row = rows.first(where: { $0.id == id }) else { return "" }
            let probe = row.probe
            return "\(probe.server.label)\t\(probe.answerText)\t\(probe.milliseconds.map { "\($0) ms" } ?? "—")"
        case .probes:
            return (["Probes", ""] + probeLines).joined(separator: "\n")
        case .report:
            let presentation = NATReportPresentation(
                report: report, isRunning: false, errorMessage: nil, selectedProbeID: nil)
            var lines = [
                "LanFi NAT test · \(report.verdict.title)",
                presentation.coverageText,
                "",
                "Local: \(report.localEndpoint.label)",
                "External: \(presentation.externalEndpointText)",
                "Mapping: \(presentation.mappingText)",
                "Filtering: \(presentation.filteringText)",
                "Port preserved: \(presentation.portPreservedText)",
                "",
                presentation.filteringNote,
                "",
            ]
            lines.append(contentsOf: probeLines)
            return lines.joined(separator: "\n")
        }
    }
}
