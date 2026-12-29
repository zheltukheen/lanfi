import AppKit
import SwiftUI
import LanFiCore

struct SubnetToolView: View {
    @ObservedObject var model: SubnetToolModel

    private var presentation: SubnetPresentation {
        SubnetPresentation(
            input: model.input, result: model.result, errorMessage: model.errorMessage)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.card) {
                controls
                if let error = model.errorMessage {
                    ToolkitErrorBanner(message: error)
                }
                if let subnet = model.result {
                    summary(subnet)
                    details(subnet)
                } else if model.errorMessage == nil {
                    ToolkitEmptyState(
                        icon: "number",
                        title: "Calculate a subnet",
                        message:
                            "CIDR maths for IPv4: network, broadcast, mask, usable range and host count. Works offline."
                    )
                }
            }
            .appContentPadding()
        }
        .onAppear {
            if model.result == nil && model.errorMessage == nil && !model.input.isEmpty {
                model.calculate()
            }
        }
    }

    private var controls: some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.compact) {
                HStack(spacing: DesignToken.Spacing.compact) {
                    TextField("CIDR or IP + netmask", text: $model.input)
                        .textFieldStyle(.roundedBorder)
                        .frame(minWidth: 180, maxWidth: 340)
                        .onSubmit { model.calculate() }
                    AppButton("Calculate", tone: .primary) { model.calculate() }
                    AppButton("This Mac", tone: .secondary) { model.useCurrentNetwork() }
                }
                HStack(spacing: DesignToken.Spacing.compact) {
                    AppButton("Copy", tone: .secondary) { copy() }
                        .disabled(model.result == nil)
                    Spacer(minLength: 0)
                    if model.result != nil {
                        StatusPill(
                            text: String(
                                format: String(localized: "%lld usable hosts"),
                                model.result?.usableHosts ?? 0),
                            tone: .good)
                    }
                }
            }
        }
    }

    private func summary(_ subnet: SubnetInfo) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.compact) {
                Text(presentation.cidrText)
                    .font(Theme.Typography.cidrValue)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                    Text("Usable range")
                        .font(.caption)
                        .foregroundColor(.secondary)
                    Text(presentation.usableRangeText)
                        .font(.body.monospacedDigit())
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
                LazyVGrid(
                    columns: [
                        GridItem(.adaptive(minimum: 160), spacing: DesignToken.Spacing.card)
                    ],
                    alignment: .leading,
                    spacing: DesignToken.Spacing.compact
                ) {
                    ToolkitMetric(title: "Network", value: presentation.networkText)
                    ToolkitMetric(title: "Broadcast", value: presentation.broadcastText)
                    ToolkitMetric(title: "Netmask", value: presentation.netmaskText)
                    ToolkitMetric(title: "Wildcard", value: presentation.wildcardText)
                    ToolkitMetric(title: "Prefix length", value: presentation.prefixText)
                    ToolkitMetric(title: "Total addresses", value: presentation.totalAddressesText)
                }
            }
        }
    }

    private func details(_ subnet: SubnetInfo) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                SectionLabel("Details")
                InspectorRow("First usable", subnet.firstUsable?.description ?? "—")
                InspectorRow("Last usable", subnet.lastUsable?.description ?? "—")
                InspectorRow("Total addresses", presentation.totalAddressesText)
                InspectorRow("Usable hosts", presentation.usableHostsText)
                InspectorRow("Prefix length", presentation.prefixText)
                InspectorRow("Network class (historical)", presentation.networkClassText)
                Text(presentation.classNote)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Divider()
                Text(presentation.rangeNote)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func copy() {
        guard let subnet = model.result else { return }
        Clipboard.copy(SubnetPresentation.copyText(for: subnet))
    }
}
