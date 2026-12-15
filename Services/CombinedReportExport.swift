import AppKit
import Foundation
import UniformTypeIdentifiers
import LanFiCore

/// The save-panel half of a combined report export, shared by the menu's quick
/// actions and the Report Builder window so both write the same file.
@MainActor
enum CombinedReportExport {
    enum Format: CaseIterable, Identifiable {
        case html
        case markdown
        case pdf

        var id: Self { self }

        var fileExtension: String {
            switch self {
            case .html: return "html"
            case .markdown: return "md"
            case .pdf: return "pdf"
            }
        }

        var contentType: UTType {
            switch self {
            case .html: return .html
            case .markdown: return UTType(filenameExtension: "md") ?? .plainText
            case .pdf: return .pdf
            }
        }

        var buttonTitle: String {
            switch self {
            case .html: return "HTML…"
            case .markdown: return "Markdown…"
            case .pdf: return "PDF…"
            }
        }
    }

    static func export(
        _ format: Format, report: CombinedReport, options: CombinedReportOptions
    ) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [format.contentType]
        panel.nameFieldStringValue =
            "LanFi-report-\(dateStamp())\(options.anonymize ? "-anonymized" : "").\(format.fileExtension)"
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let url = panel.url else { return }

        switch format {
        case .html:
            do {
                try CombinedReportExporter.html(for: report, options: options)
                    .write(to: url, atomically: true, encoding: .utf8)
            } catch {
                present(error, title: String(localized: "Could not export the report"))
            }
        case .markdown:
            do {
                try CombinedReportMarkdownExporter.markdown(for: report, options: options)
                    .write(to: url, atomically: true, encoding: .utf8)
            } catch {
                present(error, title: String(localized: "Could not export the Markdown report"))
            }
        case .pdf:
            Task {
                do {
                    let data = try await CombinedReportPDFExporter.pdf(
                        for: report, options: options)
                    try data.write(to: url)
                } catch {
                    present(error, title: String(localized: "Could not export the PDF"))
                }
            }
        }
    }

    static func dateStamp() -> String {
        TimeFormat.day.string(from: Date())
    }

    private static func present(_ error: Error, title: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = error.localizedDescription
        alert.runModal()
    }
}
