import Foundation
import LanFiCore

struct Iperf3MetricsPresentation: Equatable {
    let direction: Iperf3Direction
    let headlineTitle: String
    let headlineText: String
    let sentText: String
    let receivedText: String
    let durationText: String
    let endpointText: String

    init(report: Iperf3Report) {
        direction = report.direction
        headlineTitle = report.direction.title
        headlineText = Iperf3Format.mbps(report.headlineMegabitsPerSecond)
        sentText = Iperf3Format.mbps(report.sentMegabitsPerSecond)
        receivedText = Iperf3Format.mbps(report.receivedMegabitsPerSecond)
        durationText = report.durationSeconds.map { String(format: "%.0f s", $0) } ?? "—"
        endpointText = "\(report.host):\(report.port)"
    }
}

enum Iperf3Format {
    static func mbps(_ value: Double?, decimals: Int = 0) -> String {
        guard let value else { return "—" }
        return String(format: decimals > 0 ? "%.\(decimals)f Mbps" : "%.0f Mbps", value)
    }
}

/// Installation has its own lifecycle. It is never the measurement status.
enum Iperf3InstallPhase: Equatable {
    case installed
    case missing
    case installing
    case failed
}

enum Iperf3MeasurementPhase: Equatable {
    case idle
    case running
    case done(Double?)
    case failed(String)
}

struct Iperf3HistoryGroup: Identifiable, Equatable {
    let host: String
    let port: UInt16
    let measurements: [Iperf3Measurement]

    var id: String { "\(host):\(port)" }
}

struct Iperf3ToolPresentation: Equatable {
    let host: String
    let portText: String
    let direction: Iperf3Direction
    let duration: Int
    let report: Iperf3Report?
    let isRunning: Bool
    let isInstalled: Bool
    let isInstalling: Bool
    let installSucceeded: Bool?
    let installOutput: String?
    let errorMessage: String?
    let history: [Iperf3Measurement]
    let selectedHistoryID: UUID?

    var editableEndpointText: String {
        let port = portText.trimmingCharacters(in: .whitespacesAndNewlines)
        return port.isEmpty ? host : "\(host):\(port)"
    }

    var measuredEndpointText: String {
        guard let report else { return "—" }
        return "\(report.host):\(report.port)"
    }

    var directionNote: String {
        switch direction {
        case .upload:
            return String(localized: "Upload sends from this Mac to the server.")
        case .download:
            return String(
                localized: "Download uses iperf3 -R: the server sends to this Mac.")
        case .bidirectional:
            return String(localized: "Bidirectional measures both directions at once.")
        }
    }

    var installPhase: Iperf3InstallPhase {
        if isInstalled { return .installed }
        if isInstalling { return .installing }
        if installSucceeded == false { return .failed }
        return .missing
    }

    var installStatusText: String {
        switch installPhase {
        case .installed: return String(localized: "Installed")
        case .missing: return String(localized: "Not installed")
        case .installing: return String(localized: "Installing…")
        case .failed: return String(localized: "Install failed")
        }
    }

    var measurementPhase: Iperf3MeasurementPhase {
        if isRunning { return .running }
        if let errorMessage, !errorMessage.isEmpty { return .failed(errorMessage) }
        if let report { return .done(report.headlineMegabitsPerSecond) }
        return .idle
    }

    var measurementStatusText: String {
        switch measurementPhase {
        case .idle: return String(localized: "Ready")
        case .running: return String(localized: "Measuring…")
        case .done(let value):
            return value.map { Iperf3Format.mbps($0) } ?? String(localized: "Done")
        case .failed: return String(localized: "Failed")
        }
    }

    var metrics: Iperf3MetricsPresentation? {
        report.map(Iperf3MetricsPresentation.init(report:))
    }

    var newestFirst: [Iperf3Measurement] { Array(history.reversed()) }

    /// History grouped by endpoint, keeping the newest measurement first in
    /// each group and keeping groups in order of their newest run.
    var historyGroups: [Iperf3HistoryGroup] {
        var order: [String] = []
        var grouped: [String: (host: String, port: UInt16, items: [Iperf3Measurement])] = [:]
        for measurement in newestFirst {
            let key = "\(measurement.host):\(measurement.port)"
            if grouped[key] == nil {
                order.append(key)
                grouped[key] = (measurement.host, measurement.port, [measurement])
            } else {
                grouped[key]?.items.append(measurement)
            }
        }
        return order.compactMap { key in
            guard let group = grouped[key] else { return nil }
            return Iperf3HistoryGroup(
                host: group.host, port: group.port, measurements: group.items)
        }
    }

    var selectedMeasurement: Iperf3Measurement? {
        guard let selectedHistoryID else { return nil }
        return history.first { $0.id == selectedHistoryID }
    }

    var resolvedHistoryID: UUID? { selectedMeasurement?.id }

    /// Copy follows the selected history row when there is one; otherwise it
    /// follows the current report. An empty result means there is nothing to copy.
    var exportText: String {
        if let selectedMeasurement {
            return Self.copyText(measurement: selectedMeasurement)
        }
        if let report {
            return Self.copyText(report: report)
        }
        return ""
    }

    static func copyText(report: Iperf3Report) -> String {
        """
        LanFi iperf3 \(report.host):\(report.port) (\(report.direction.title))
        Headline: \(Iperf3Format.mbps(report.headlineMegabitsPerSecond, decimals: 1))
        Sent: \(Iperf3Format.mbps(report.sentMegabitsPerSecond, decimals: 1))
        Received: \(Iperf3Format.mbps(report.receivedMegabitsPerSecond, decimals: 1))
        """
    }

    static func copyText(measurement: Iperf3Measurement) -> String {
        """
        LanFi iperf3 \(measurement.host):\(measurement.port) (\(measurement.direction.title))
        Headline: \(Iperf3Format.mbps(measurement.headlineMegabitsPerSecond, decimals: 1))
        Tested: \(measurement.testedAt.formatted(date: .abbreviated, time: .shortened))
        """
    }
}
