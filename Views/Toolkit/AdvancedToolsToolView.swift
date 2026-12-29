import AppKit
import SwiftUI

/// Specialised system tools that used to open their own Tool window. They now
/// live in the toolkit and run in-place; external apps are plain links.
struct AdvancedToolsToolView: View {
    @State private var selectedID = ToolCatalog.all.first?.id ?? "custom"

    private var selected: DiagnosticTool? {
        ToolCatalog.tool(id: selectedID)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                controls
                // Each tool keeps its console model in `ToolConsoleStore`, so
                // switching the picker or leaving Advanced Tools does not wipe
                // the draft, output or a running task. No view identity reset.
                ToolConsoleView(toolID: selectedID)
                externalLinks
            }
            .appContentPadding()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var controls: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.compact) {
                HStack(alignment: .top, spacing: DesignToken.Spacing.compact) {
                    Text("Tool")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Picker("Tool", selection: $selectedID) {
                        ForEach(ToolCatalog.all) { tool in
                            Label(tool.title, systemImage: tool.icon).tag(tool.id)
                        }
                    }
                    .labelsHidden()
                    .frame(width: 240)
                    if let selected {
                        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                            Text(selected.title)
                                .font(Theme.Typography.captionEmphasis)
                            Text(selected.description)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }

    private var externalLinks: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                SectionLabel("External tools")
                Text(
                    "These apps open outside LanFi. LinkLiar changes a MAC address; Wireshark captures network packets."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: DesignToken.Spacing.card) {
                    AppButton(
                        "LinkLiar — MAC address spoofer…", systemImage: "link", tone: .quiet
                    ) {
                        NSWorkspace.shared.open(
                            URL(string: "https://github.com/halo/LinkLiar/releases")!)
                    }
                    AppButton("Wireshark…", systemImage: "waveform.path.ecg", tone: .quiet) {
                        NSWorkspace.shared.open(
                            URL(string: "https://www.wireshark.org/download.html")!)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }
}
