import AppKit
import SwiftUI
import LanFiCore

struct SubnetToolView: View {
    @ObservedObject var model: SubnetToolModel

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
            if model.result == nil && model.errorMessage == nil && !model.input.isEmpty { model.calculate() }
        }
    }

    private var controls: some View {
        ToolkitCard {
            HStack(spacing: DesignToken.Spacing.compact) {
                TextField("CIDR or IP + netmask", text: $model.input)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 340)
                    .onSubmit { model.calculate() }
                AppButton("Calculate", tone: .primary) { model.calculate() }
                AppButton("This Mac", tone: .secondary) { model.useCurrentNetwork() }
                AppButton("Copy", tone: .secondary) { copy() }
                    .disabled(model.result == nil)
                Spacer()
                if let subnet = model.result {
                    StatusPill(
                        text: String(
                            format: String(localized: "%lld usable hosts"),
                            subnet.usableHosts),
                        tone: .good)
                }
            }
        }
    }

    private func summary(_ subnet: SubnetInfo) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.compact) {
                HStack(alignment: .firstTextBaseline) {
                    Text(subnet.cidr)
                        .font(Theme.Typography.cidrValue)
                    Spacer()
                    Text("Usable range").font(.caption).foregroundColor(.secondary)
                    Text(
                        subnet.firstUsable == subnet.lastUsable
                            ? subnet.firstUsable?.description ?? "—"
                            : "\(subnet.firstUsable?.description ?? "—") – \(subnet.lastUsable?.description ?? "—")"
                    )
                    .font(.body.monospacedDigit())
                    .textSelection(.enabled)

                }
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 130), spacing: DesignToken.Spacing.card)],
                    alignment: .leading,
                    spacing: DesignToken.Spacing.compact
                ) {
                    ToolkitMetric(title: "Network", value: subnet.network.description)
                    ToolkitMetric(title: "Broadcast", value: subnet.broadcast.description)
                    ToolkitMetric(title: "Netmask", value: subnet.netmask.description)
                    ToolkitMetric(title: "Wildcard", value: subnet.wildcard.description)
                }
            }
        }
    }

    private func details(_ subnet: SubnetInfo) -> some View {
        ToolkitCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                SectionLabel("Details")
                InspectorRow("Total addresses", "\(subnet.totalAddresses)")
                InspectorRow("Prefix length", "/\(subnet.prefixLength)")
                InspectorRow("Network class", classLabel(subnet))
                Divider()
                Text(
                    "A /31 is treated as a point-to-point link with two usable addresses; a /32 has one."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
            }
        }
    }

    private func classLabel(_ subnet: SubnetInfo) -> String {
        let first = (subnet.network.value >> 24) & 0xff
        switch first {
        case 1...126: return "A"
        case 128...191: return "B"
        case 192...223: return "C"
        case 224...239: return "D (multicast)"
        case 240...255: return "E (reserved)"
        default: return "—"
        }
    }

    private func copy() {
        guard let subnet = model.result else { return }
        let text = """
            LanFi subnet \(subnet.cidr)
            Network: \(subnet.network)
            Broadcast: \(subnet.broadcast)
            Netmask: \(subnet.netmask)
            Wildcard: \(subnet.wildcard)
            Usable: \(subnet.firstUsable?.description ?? "—") – \(subnet.lastUsable?.description ?? "—")
            Hosts: \(subnet.usableHosts)
            """
        Clipboard.copy(text)
    }
}
