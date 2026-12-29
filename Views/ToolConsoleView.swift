import SwiftUI
import UniformTypeIdentifiers

struct ToolConsoleView: View {
    let toolID: String
    /// Owned by `ToolConsoleStore`, so switching the picker or leaving Advanced
    /// Tools keeps arguments, output, previous result and a running task.
    @ObservedObject private var model: ToolConsoleModel

    init(toolID: String) {
        self.toolID = toolID
        _model = ObservedObject(wrappedValue: ToolConsoleStore.shared.model(for: toolID))
    }

    private var presentation: ToolConsolePresentation {
        ToolConsolePresentation(
            tool: model.tool, executable: model.executable, arguments: model.arguments,
            output: model.output, running: model.running, startedAt: model.startedAt,
            finishedAt: model.finishedAt, lastResult: model.lastResult,
            isInstalling: model.isInstalling, installSucceeded: model.installSucceeded,
            installOutput: model.installOutput, errorMessage: model.errorMessage)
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
                Text(tool.description)
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if model.executable == nil {
                    installBanner(tool)
                }
                HStack(spacing: DesignToken.Spacing.small) {
                    Text(presentation.availabilityText)
                        .font(.caption.monospaced())
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: DesignToken.Spacing.small)
                    StatusPill(text: presentation.statusText, tone: statusTone)
                    Text(presentation.lastResultText)
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                if !presentation.statusDetailText.isEmpty {
                    Text(presentation.statusDetailText)
                        .font(.caption2)
                        .foregroundColor(AppPalette.warning)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                }
                HStack(spacing: DesignToken.Spacing.compact) {
                    if model.running {
                        AppButton("Stop", tone: .secondary) { model.stop() }
                    } else {
                        AppButton(
                            "Run", tone: .primary, isBusy: false,
                            isEnabled: presentation.isAvailable
                        ) { model.run() }
                    }
                    TextField("Arguments", text: $model.arguments)
                        .textFieldStyle(.roundedBorder)
                        .font(.caption.monospaced())
                        .disabled(model.running)
                }
                HStack {
                    AppButton(
                        "Copy output", tone: .quiet, isEnabled: presentation.canCopyOrSave
                    ) {
                        Clipboard.copy(model.output)
                    }
                    AppButton("Save…", tone: .quiet, isEnabled: presentation.canCopyOrSave) { save() }
                    Spacer()
                }
                .controlSize(.small)
                if let error = model.errorMessage {
                    ToolkitErrorBanner(message: error)
                }
                ScrollView {
                    Text(presentation.outputText)
                        .font(Theme.Typography.codeCaption)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                        .padding(DesignToken.Spacing.small)
                }
                .frame(minHeight: 220, maxHeight: 360)
                .background(Theme.Surface.card)
                .clipShape(RoundedRectangle(cornerRadius: DesignToken.Radius.control))
            } else {
                Text("Unknown tool").foregroundColor(.secondary)
            }
        }
        .padding(DesignToken.Spacing.large)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private var statusTone: StatusTone {
        switch presentation.status {
        case .idle, .cancelled: return .neutral
        case .running: return .running
        case .completed(let exitCode): return exitCode == 0 ? .good : .warning
        case .timedOut: return .warning
        case .launchFailed: return .bad
        }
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
                            .fixedSize(horizontal: false, vertical: true)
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
        model.saveOutput(to: url)
    }
}
