import Foundation
import LanFiCore

/// One document that carries the evidence a support call or a client handover
/// needs: the current scan, the survey, security findings, diagnostics, speed
/// history and recent monitor events. Rendering lives in
/// `CombinedReportExporter`; this value is pure so it can be tested.
struct CombinedReport: Equatable {
    struct ScanRow: Equatable {
        let ssid: String
        /// The user's alias for this BSSID, when one is set.
        var alias: String? = nil
        let bssid: String
        let band: String
        let channel: Int
        let widthMHz: Int
        let signal: Int
        let quality: Int?
        let security: String
    }

    struct SurveySummary: Equatable {
        let name: String
        let sampleCount: Int
        let averageRSSI: Int?
        let weakestRSSI: Int?
        let strongestRSSI: Int?
        /// G9 verdict, absent when no requirement is enabled.
        var requirementSummary: String? = nil
        var verdict: String? = nil
        /// G7: points recorded on an 802.11b-only BSSID, when any were.
        var legacySampleCount: Int = 0
        /// G13: the planned-AP roaming simulation, when APs are placed.
        var roamingSummary: String? = nil
        /// The placed APs, so the HTML report lists each one and opens its
        /// placement and radio details on click.
        var accessPoints: [AccessPointRow] = []

        struct AccessPointRow: Equatable {
            let index: Int
            /// The placed name, falling back to a numbered AP label.
            let name: String
            let band: String
            let channel: Int
            let txPowerDbm: Double
            /// `SurveyAntennaPattern.rawValue`, so the exporter owns the copy.
            let pattern: String
            let beamwidthDegrees: Double
            let headingDegrees: Double
            let xPercent: Int
            let yPercent: Int
        }
    }

    /// One decoded field row, so the report carries the values that only the
    /// inspector and the column picker used to show.
    struct FieldRow: Equatable {
        let ssid: String
        let bssid: String
        let key: String
        let label: String
        let value: String
    }

    struct Finding: Equatable {
        let severity: String
        let title: String
        let detail: String
        let bssid: String
    }

    struct DiagnosticRow: Equatable {
        let title: String
        let status: String
        let value: String
        let detail: String
    }

    /// The layered "Wi-Fi or provider" verdict from the latest Internet Check.
    /// A layer that was not measured keeps nil, so the report says "Not
    /// measured" instead of printing a pass.
    struct PathVerdict: Equatable {
        struct LayerRow: Equatable {
            let layer: String
            let passed: Bool?
            let detail: String
        }

        let owner: String
        let firstFailure: String?
        let layers: [LayerRow]

        static func make(_ diagnosis: PathDiagnosis) -> PathVerdict {
            PathVerdict(
                owner: diagnosis.owner.title,
                firstFailure: diagnosis.firstFailure?.title,
                layers: diagnosis.checks.map { check in
                    LayerRow(layer: check.layer.title, passed: check.passed, detail: check.detail)
                })
        }

        /// "Pass", "Fail" or "Not measured", shared by the HTML and Markdown
        /// writers so both describe a layer the same way.
        static func status(for passed: Bool?) -> String {
            switch passed {
            case .some(true): return "Pass"
            case .some(false): return "Fail"
            case .none: return "Not measured"
            }
        }
    }

    struct SpeedRow: Equatable {
        let at: Date
        let downloadMbps: Double?
        let uploadMbps: Double?
        let latencyMilliseconds: Double?
        let grade: String?
    }

    struct EventRow: Equatable {
        let at: Date
        let kind: String
        let detail: String
    }

    /// One band's slice of the survey walk, printed beside the survey summary.
    struct BandRow: Equatable {
        let band: String
        let sampleCount: Int
        let averageRSSI: Int?
        let range: String
    }

    /// G10 verdict over the stored monitor history. Absent when the monitor
    /// has no samples, so a report never claims a score it cannot back.
    struct ReliabilitySummary: Equatable {
        struct ProblemRow: Equatable {
            let title: String
            let count: Int
            let range: String
        }

        let grade: String
        let score: Int?
        let detail: String
        let problems: [ProblemRow]

        static func make(_ assessment: ReliabilityAssessment) -> ReliabilitySummary? {
            guard assessment.sampleCount > 0 else { return nil }
            var detail: String
            if let score = assessment.score {
                detail = String(
                    format: String(
                        localized: "%lld of 100 · %lld samples over %@ · average %lld dBm"),
                    score, assessment.sampleCount,
                    TimeFormat.duration(assessment.observedSeconds),
                    assessment.averageRSSI ?? 0)
            } else {
                detail = String(
                    format: String(localized: "Not enough data: %lld samples over %@."),
                    assessment.sampleCount,
                    TimeFormat.duration(assessment.observedSeconds))
            }
            if assessment.unobservedSeconds >= 60 {
                detail +=
                    " · "
                    + String(
                        format: String(localized: "not observed for %@"),
                        TimeFormat.duration(assessment.unobservedSeconds))
            }
            let formatter = DateFormatter()
            formatter.dateStyle = .short
            formatter.timeStyle = .short
            let problems = assessment.problems.map { problem in
                ProblemRow(
                    title: problem.signal.title, count: problem.count,
                    range:
                        "\(formatter.string(from: problem.firstAt)) – \(formatter.string(from: problem.lastAt))"
                )
            }
            return ReliabilitySummary(
                grade: assessment.grade.title, score: assessment.score, detail: detail,
                problems: problems)
        }
    }

    /// One BSSID change from the monitor's own samples. The report keeps the
    /// flags apart from the copy, so the exporter owns the wording.
    struct HandoffRow: Equatable {
        let at: Date
        let fromBSSID: String
        let toBSSID: String
        let rssiAtHandoff: Int
        let rssiAfter: Int
        let dwellSeconds: Int
        let isWeakLanding: Bool
        let isDrop: Bool

        /// The report's note for this step. It lives on the row so the HTML and
        /// Markdown writers cannot describe the same step two ways.
        var note: String {
            var notes: [String] = []
            if isWeakLanding { notes.append("landed weak") }
            if isDrop { notes.append("dropped 10 dB or more") }
            return notes.isEmpty ? "—" : notes.joined(separator: " · ")
        }
    }

    /// G35: what the Mac did during a walk. It is a log, not a recommendation:
    /// the dwell time and the RSSI are measured; the next step is not.
    struct HandoffSummary: Equatable {
        let ssid: String
        let sampleCount: Int
        let observedSeconds: Int
        let pauseCount: Int
        let typicalRSSI: Int?
        let steps: [HandoffRow]

        static func make(_ log: CorridorHandoffLog) -> HandoffSummary? {
            guard log.sampleCount > 0 else { return nil }
            return HandoffSummary(
                ssid: log.ssid,
                sampleCount: log.sampleCount,
                observedSeconds: log.observedSeconds,
                pauseCount: log.pauseCount,
                typicalRSSI: log.typicalHandoffRSSI,
                steps: log.steps.map { step in
                    HandoffRow(
                        at: step.at,
                        fromBSSID: step.fromBSSID,
                        toBSSID: step.toBSSID,
                        rssiAtHandoff: step.rssiAtHandoff,
                        rssiAfter: step.rssiAfter,
                        dwellSeconds: step.dwellSeconds,
                        isWeakLanding: step.isWeakLanding,
                        isDrop: step.isDrop)
                })
        }
    }

    /// One configuration change between the saved baseline and the live scan.
    struct DriftRow: Equatable {
        let field: String
        let ssid: String
        let bssid: String
        let from: String
        let to: String
        let isRegression: Bool
    }

    /// G36: the access-point changes since the newest saved snapshot. Signal is
    /// absent on purpose: a person changed the AP, not the walk.
    struct DriftSummary: Equatable {
        let baselineLabel: String
        let baselineAt: Date
        let appearedCount: Int
        let disappearedCount: Int
        let rows: [DriftRow]

        static func make(_ report: ConfigDriftReport) -> DriftSummary {
            DriftSummary(
                baselineLabel: report.baselineLabel,
                baselineAt: report.baselineCreatedAt,
                appearedCount: report.appearedCount,
                disappearedCount: report.disappearedCount,
                rows: report.changes.map { change in
                    DriftRow(
                        field: change.title,
                        ssid: change.ssid,
                        bssid: change.bssid,
                        from: change.from,
                        to: change.to,
                        isRegression: change.isRegression)
                })
        }
    }

    /// Per-site branding for a client handover. Optional so reports made from
    /// an unnamed survey keep the generic LanFi header.
    struct Branding: Equatable {
        let title: String?
        let clientName: String?
        let notes: String?
    }

    let generatedAt: Date
    let branding: Branding?
    let networkCount: Int
    let averageQuality: Int
    let scan: [ScanRow]
    let survey: SurveySummary?
    let findings: [Finding]
    let diagnostics: [DiagnosticRow]
    let speedTests: [SpeedRow]
    let events: [EventRow]
    let reliability: ReliabilitySummary?
    var decodedFields: [FieldRow] = []
    var bands: [BandRow] = []
    var handoff: HandoffSummary? = nil
    var drift: DriftSummary? = nil
    var pathVerdict: PathVerdict? = nil
}

enum CombinedReportBuilder {
    static func make(
        generatedAt: Date = Date(),
        networks: [NetworkModel],
        analysis: AnalysisReport,
        survey: SurveyProject?,
        diagnostics: DiagnosticsReport?,
        speedTests: [ThroughputMeasurement],
        events: [MonitorEvent],
        monitorSamples: [MonitorSample] = [],
        annotations: [String: NetworkAnnotation] = [:],
        handoffLog: CorridorHandoffLog? = nil,
        driftReport: ConfigDriftReport? = nil,
        maximumEvents: Int = 40,
        maximumFieldRows: Int = 400
    ) -> CombinedReport {
        let scan =
            networks
            .sorted { $0.signal > $1.signal }
            .map { network in
                CombinedReport.ScanRow(
                    ssid: network.displaySSID,
                    alias: annotations[network.id].map { $0.alias }
                        .flatMap { $0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : $0 },
                    bssid: network.bssid,
                    band: network.bandLabel,
                    channel: network.channel,
                    widthMHz: network.channelWidthMHz,
                    signal: network.signal,
                    quality: analysis.metricsByNetworkId[network.id]?.qualityScore,
                    security: network.security
                )
            }

        let surveySummary: CombinedReport.SurveySummary? = survey.map { project in
            let values = project.samples.map(\.rssi)
            let validation = SurveyValidator.evaluate(
                samples: project.samples, requirement: project.requirement)
            return CombinedReport.SurveySummary(
                name: project.name,
                sampleCount: values.count,
                averageRSSI: values.isEmpty
                    ? nil : Int((Double(values.reduce(0, +)) / Double(values.count)).rounded()),
                weakestRSSI: values.min(),
                strongestRSSI: values.max(),
                requirementSummary: validation.map(\.requirement.summary),
                verdict: validation?.reportLine,
                legacySampleCount: project.samples.filter { $0.legacyOnly == true }.count,
                roamingSummary: RoamingSimulator.simulate(project: project)?.summary,
                accessPoints: project.accessPoints.enumerated().map { index, ap in
                    CombinedReport.SurveySummary.AccessPointRow(
                        index: index + 1,
                        name: ap.displayName(index: index),
                        band: ap.band,
                        channel: ap.channel,
                        txPowerDbm: ap.txPowerDbm,
                        pattern: ap.antennaPattern.rawValue,
                        beamwidthDegrees: ap.antennaPattern.beamwidthDegrees,
                        headingDegrees: ap.antennaHeading,
                        xPercent: Int((ap.x * 100).rounded()),
                        yPercent: Int((ap.y * 100).rounded()))
                }
            )
        }

        let findings = analysis.securityFindings.map { finding in
            CombinedReport.Finding(
                severity: label(for: finding.severity),
                title: finding.title,
                detail: finding.detail,
                bssid: finding.bssid
            )
        }

        let diagnosticRows =
            diagnostics?.checks.map { check in
                CombinedReport.DiagnosticRow(
                    title: check.title,
                    status: check.status.label,
                    value: check.value,
                    detail: check.detail
                )
            } ?? []

        let speedRows = speedTests.suffix(10).map { measurement in
            CombinedReport.SpeedRow(
                at: measurement.testedAt,
                downloadMbps: measurement.report.downloadMbps,
                uploadMbps: measurement.report.uploadMbps,
                latencyMilliseconds: measurement.report.latencyMilliseconds,
                grade: measurement.report.bufferbloatGrade
            )
        }

        let eventRows = events.suffix(max(1, maximumEvents)).map { event in
            CombinedReport.EventRow(at: event.at, kind: event.kind.title, detail: event.detail)
        }

        let reliability = CombinedReport.ReliabilitySummary.make(
            ReliabilityAssessor.assess(
                samples: monitorSamples.map { ReliabilitySample(at: $0.at, rssi: $0.rssi) },
                signals: events.compactMap { event in
                    event.kind.reliabilitySignal.map {
                        ReliabilitySignalRecord(signal: $0, at: event.at)
                    }
                }))

        // Strongest networks first, capped so a dense scan does not turn the
        // report into a thousand-row IE dump.
        let fieldRows: [CombinedReport.FieldRow] = Array(
            networks
                .sorted { $0.signal > $1.signal }
                .prefix(30)
                .flatMap { network in
                    DecodedFieldCatalog.fields(for: network).map { field in
                        CombinedReport.FieldRow(
                            ssid: network.displaySSID, bssid: network.bssid,
                            key: field.key, label: field.label, value: field.value)
                    }
                }
                .prefix(max(0, maximumFieldRows)))

        let bandRows: [CombinedReport.BandRow] =
            survey.map { project in
                SurveyBandComparison.summaries(samples: project.samples)
                    .filter(\.hasData)
                    .map { summary in
                        CombinedReport.BandRow(
                            band: summary.scope.title,
                            sampleCount: summary.sampleCount,
                            averageRSSI: summary.averageRSSI,
                            range: summary.weakestRSSI.map { weakest in
                                String(
                                    format: "%lld…%lld dBm", weakest,
                                    summary.strongestRSSI ?? weakest)
                            } ?? "—")
                    }
            } ?? []

        let branding = survey.flatMap { project -> CombinedReport.Branding? in
            let title = project.reportTitle?.trimmingCharacters(in: .whitespacesAndNewlines)
            let client = project.clientName?.trimmingCharacters(in: .whitespacesAndNewlines)
            let notes = project.reportNotes?.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !(title ?? "").isEmpty || !(client ?? "").isEmpty || !(notes ?? "").isEmpty
            else { return nil }
            return CombinedReport.Branding(
                title: (title ?? "").isEmpty ? nil : title,
                clientName: (client ?? "").isEmpty ? nil : client,
                notes: (notes ?? "").isEmpty ? nil : notes)
        }

        return CombinedReport(
            generatedAt: generatedAt,
            branding: branding,
            networkCount: networks.count,
            averageQuality: analysis.averageQuality,
            scan: scan,
            survey: surveySummary,
            findings: findings,
            diagnostics: diagnosticRows,
            speedTests: speedRows,
            events: eventRows,
            reliability: reliability,
            decodedFields: fieldRows,
            bands: bandRows,
            handoff: handoffLog.flatMap(CombinedReport.HandoffSummary.make),
            drift: driftReport.map(CombinedReport.DriftSummary.make),
            pathVerdict: diagnostics?.pathDiagnosis.map(CombinedReport.PathVerdict.make)
        )
    }

    /// Most severe first, so the HTML can render findings in priority order.
    static func sortedFindings(_ findings: [CombinedReport.Finding]) -> [CombinedReport.Finding] {
        let order = ["Critical": 0, "Warning": 1, "Info": 2]
        return findings.sorted { order[$0.severity, default: 3] < order[$1.severity, default: 3] }
    }

    private static func label(for severity: IssueSeverity) -> String {
        switch severity {
        case .critical: return "Critical"
        case .warning: return "Warning"
        case .info: return "Info"
        }
    }
}
