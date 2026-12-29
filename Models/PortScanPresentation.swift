import Foundation
import LanFiCore

/// Protocol is part of a scan row's identity: port 53 on TCP and port 53 on
/// UDP are two different probes and must never share a selection.
enum PortProtocol: String, CaseIterable, Sendable {
    case tcp
    case udp

    var title: String {
        switch self {
        case .tcp: return String(localized: "TCP")
        case .udp: return String(localized: "UDP")
        }
    }
}

struct PortScanRow: Identifiable, Equatable {
    let transport: PortProtocol
    let result: PortScanResult

    var id: String { "\(transport.rawValue)|\(result.port)" }
    var portLabel: String { "\(result.port)/\(transport.rawValue)" }
    var serviceText: String { result.service ?? "—" }
    var detailText: String { result.detail ?? "" }
    var responseText: String { PortScanFormat.milliseconds(result.responseMilliseconds) }

    /// The state column says what happened in words. Colour is only a second cue.
    var stateName: String {
        switch result.state {
        case .open: return String(localized: "Open")
        case .closed: return String(localized: "Closed")
        case .filtered: return String(localized: "Filtered")
        }
    }

    var copyLine: String {
        "\(portLabel)\t\(serviceText)\t\(stateName)\t\(responseText)"
    }
}

enum PortScanFormat {
    static func milliseconds(_ value: Double?) -> String {
        guard let value else { return "—" }
        return String(format: "%.1f ms", value)
    }
}

enum PortScanPhase: Equatable {
    case empty
    case loading(completed: Int, total: Int)
    case partial(completed: Int, total: Int)
    case complete
    case failed(String)
}

enum PortScanCopyScope: Equatable {
    case visible
    case selected(String?)
}

/// Pure presentation for the Port Scan screen: protocol-aware rows, the phase
/// of a streamed scan (empty, loading, partial, complete, failed) and copy text
/// limited to the requested scope. The scan algorithm itself stays in the model.
struct PortScanPresentation: Equatable {
    let host: String
    let portSpec: String
    let tcpResults: [PortScanResult]
    let udpResults: [PortScanResult]
    let isRunning: Bool
    let totalPorts: Int
    let errorMessage: String?
    let selectedID: String?

    var tcpRows: [PortScanRow] { tcpResults.map { PortScanRow(transport: .tcp, result: $0) } }
    var udpRows: [PortScanRow] { udpResults.map { PortScanRow(transport: .udp, result: $0) } }
    var visibleRows: [PortScanRow] { tcpRows + udpRows }

    var selectedRowID: String? {
        guard let selectedID else { return nil }
        return visibleRows.contains(where: { $0.id == selectedID }) ? selectedID : nil
    }

    var selectedRow: PortScanRow? {
        guard let selectedRowID else { return nil }
        return visibleRows.first(where: { $0.id == selectedRowID })
    }

    var phase: PortScanPhase {
        if let errorMessage, !errorMessage.isEmpty, tcpResults.isEmpty, udpResults.isEmpty {
            return .failed(errorMessage)
        }
        if isRunning {
            let total = max(totalPorts, 0)
            if tcpResults.isEmpty {
                return .loading(completed: 0, total: total)
            }
            return .partial(completed: tcpResults.count, total: total)
        }
        if tcpResults.isEmpty && udpResults.isEmpty { return .empty }
        return .complete
    }

    var openCount: Int { tcpResults.filter { $0.state == .open }.count }
    var closedCount: Int { tcpResults.filter { $0.state == .closed }.count }
    var filteredCount: Int { tcpResults.filter { $0.state == .filtered }.count }

    var statusText: String {
        if isRunning {
            if totalPorts > 0 {
                return String(
                    format: String(localized: "Scanning %lld/%lld"),
                    tcpResults.count, totalPorts)
            }
            return String(localized: "Scanning…")
        }
        guard !tcpResults.isEmpty || !udpResults.isEmpty else {
            return String(localized: "Ready")
        }
        return String(
            format: String(localized: "%lld/%lld open"), openCount,
            max(tcpResults.count, 1))
    }

    var warnsEveryPortOpen: Bool {
        tcpResults.count > 5 && openCount == tcpResults.count
    }

    static func copyText(
        host: String, rows: [PortScanRow], selectedID: String?, scope: PortScanCopyScope
    ) -> String {
        switch scope {
        case .visible:
            var lines = ["LanFi port scan \(host)", ""]
            lines.append(contentsOf: rows.map(\.copyLine))
            return lines.joined(separator: "\n")
        case .selected(let id):
            guard let id, let row = rows.first(where: { $0.id == id }) else { return "" }
            return row.copyLine
        }
    }

    var copyText: String {
        Self.copyText(host: host, rows: visibleRows, selectedID: nil, scope: .visible)
    }
}
