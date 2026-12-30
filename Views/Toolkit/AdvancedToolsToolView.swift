import AppKit
import SwiftUI

/// Specialised system tools that used to open their own Tool window. They now
/// live in the toolkit and run in-place; external apps are plain links.
struct AdvancedToolsToolView: View {
    @ObservedObject var toolkit: ToolkitViewModel

    private var selectedID: String {
        if let id = toolkit.currentSubroute, ToolCatalog.tool(id: id) != nil { return id }
        return ToolCatalog.all.first?.id ?? "custom"
    }

    var body: some View {
        VStack(spacing: 0) {
            ToolkitHeaderBar {
                Picker(
                    "Tool",
                    selection: Binding(
                        get: { selectedID },
                        set: { toolkit.select(.advancedTools, subroute: $0) }
                    )
                ) {
                    ForEach(ToolCatalog.all) { tool in
                        Label(tool.title, systemImage: tool.icon).tag(tool.id)
                    }
                }
                .frame(maxWidth: DesignToken.Layout.controlWidthLarge)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                    // Each tool keeps its console model in `ToolConsoleStore`, so
                    // switching the picker or leaving Advanced Tools does not wipe
                    // the draft, output or a running task. No view identity reset.
                    ToolConsoleView(toolID: selectedID)
                    externalLinks
                }
                .appContentPadding()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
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
