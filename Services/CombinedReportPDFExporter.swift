import Foundation
import LanFiCore

/// Renders the combined report to PDF with the same HTML the browser export
/// uses, so both handover documents stay identical.
@MainActor
enum CombinedReportPDFExporter {
    static func pdf(
        for report: CombinedReport, options: CombinedReportOptions = .all
    ) async throws -> Data {
        try await HTMLPDFExporter.pdf(
            html: CombinedReportExporter.html(for: report, options: options))
    }
}
