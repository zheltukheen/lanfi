import SwiftUI
import UniformTypeIdentifiers

struct ToolConsoleView: View {
    let toolID: String
    /// Owned by `ToolConsoleStore`, so switching the picker or leaving Advanced
    /// Tools keeps arguments, output and a running task.
    @ObservedObject private var model: ToolConsoleModel

    init(toolID: String) {
        self.toolID = toolID
        _model = ObservedObject(wrappedValue: ToolConsoleStore.shared.model(for: toolID))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.compact) {
            if let tool = model.tool {
                HStack {
                    Label(tool.title, systemImage: tool.icon).font(Theme.Typography.heading)
                    Spacer()
                    Text(tool.category).font(.caption).foregroundColor(.secondary)
                    Button {
                        NSApp.keyWindow?.toggleFullScreen(nil)
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                    }
                    .buttonStyle(.borderless)
                    .help("Toggle full screen")
                    .accessibilityLabel("Toggle full screen")
                }
                Text(tool.description).font(.caption).foregroundColor(.secondary)
                if model.executable == nil {
                    installBanner(tool)
                }
                HStack {
                    Text(model.executable ?? String(localized: "Not found"))
                        .font(.caption.monospaced()).lineLimit(1)
                    Spacer()
                    AppButton(
                        "Run", tone: .primary, isBusy: model.running,
                        isEnabled: !(model.running || model.executable == nil)
                    ) { model.run() }
                }
                TextField("Arguments", text: $model.arguments)
                    .textFieldStyle(.roundedBorder)
                    .font(.caption.monospaced())
                HStack {
                    AppButton(
                        "Copy output", tone: .quiet, isEnabled: !model.output.isEmpty
                    ) {
                        Clipboard.copy(model.output)
                    }
                    AppButton("Save…", tone: .quiet, isEnabled: !model.output.isEmpty) { save() }
                    Spacer()
                    if let startedAt = model.startedAt {
                        Text(
                            String(
                                format: String(localized: "Last run %@"),
                                startedAt.formatted(date: .omitted, time: .standard))
                        )
                        .font(.caption2)
                        .foregroundColor(.secondary)
                    }
                }
                .controlSize(.small)
                ScrollView {
                    Text(model.output.isEmpty ? "Run the tool to see output." : model.output)
                        .font(Theme.Typography.codeCaption)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(DesignToken.Spacing.small)
                }
                .background(Theme.Surface.card)
                .clipShape(RoundedRectangle(cornerRadius: DesignToken.Radius.control))
            } else {
                Text("Unknown tool").foregroundColor(.secondary)
            }
        }
        .padding(DesignToken.Spacing.large)
        .frame(minWidth: 800, minHeight: 520)
    }

    @ViewBuilder
    private func installBanner(_ tool: DiagnosticTool) -> some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.micro) {
            HStack(spacing: DesignToken.Spacing.small) {
                Image(systemName: "shippingbox")
                    .foregroundColor(AppPalette.warning)
                VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                    Text("\(tool.title) is not installed")
                        .font(Theme.Typography.captionEmphasis)
                    if let hint = tool.installHint {
                        Text(hint)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .textSelection(.enabled)
                    }
                }
                Spacer()
                if let package = tool.brewPackage {
                    AppButton(
                        localized: model.installSucceeded == false ? "Try Again" : "Install",
                        systemImage: "arrow.down.circle", tone: .primary, isBusy: model.isInstalling
                    ) {
                        model.install(package)
                    }
                    AppButton("Copy command", tone: .quiet) {
                        Clipboard.copy(ToolInstaller.command(for: package))
                    }
                    .font(.caption2)
                }
            }
            if let installOutput = model.installOutput, !installOutput.isEmpty {
                Text(installOutput)
                    .font(Theme.Typography.codeCaptionSmall)
                    .foregroundColor(model.installSucceeded == true ? .secondary : AppPalette.warning)
                    .lineLimit(8)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(DesignToken.Spacing.small)
        .background(
            DesignToken.Surface.warningFill,
            in: RoundedRectangle(cornerRadius: DesignToken.Radius.control))
    }

    private func save() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "LanFi-\(toolID).txt"
        panel.allowedContentTypes = [.plainText]
        guard panel.runModal() == .OK, let url = panel.url else { return }
        try? model.output.write(to: url, atomically: true, encoding: .utf8)
    }
}
