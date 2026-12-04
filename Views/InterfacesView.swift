import SwiftUI

/// Network Monitor overview. It leads with the one interface that actually
/// carries traffic and keeps every other interface collapsed until it is
/// needed, so the screen answers "how am I connected?" before it becomes a
/// wall of counters.
struct InterfacesView: View {
    @ObservedObject var interfaces: InterfacesViewModel
    @State private var showInactive = false

    private var activeInterfaces: [SystemInterface] {
        interfaces.report.interfaces.filter { item in
            item.isUp && (item.isPrimary || !item.ipv4.isEmpty || !item.ipv6.isEmpty || item.kind == .wifi)
        }
    }

    private var inactiveInterfaces: [SystemInterface] {
        interfaces.report.interfaces.filter { !activeInterfaces.contains($0) }
    }

    private var primaryInterface: SystemInterface? {
        interfaces.report.interfaces.first(where: \.isPrimary) ?? activeInterfaces.first
    }

    private var otherActive: [SystemInterface] {
        activeInterfaces.filter { $0.id != primaryInterface?.id }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
                header
                if interfaces.report.interfaces.isEmpty {
                    emptyState
                } else {
                    if let primaryInterface {
                        PrimaryInterfaceCard(
                            interface: primaryInterface,
                            report: interfaces.report
                        )
                    }
                    if !otherActive.isEmpty {
                        sectionLabel(
                            String(
                                format: String(localized: "Other active interfaces (%lld)"),
                                otherActive.count))
                        VStack(spacing: DesignToken.Spacing.micro) {
                            ForEach(otherActive) { item in
                                CompactInterfaceRow(interface: item)
                            }
                        }
                    }
                    if !inactiveInterfaces.isEmpty {
                        AppDisclosureGroup(isExpanded: $showInactive) {
                            HStack(spacing: DesignToken.Spacing.micro) {
                                Image(systemName: "eye.slash")
                                    .font(.caption2)
                                Text(
                                    String(
                                        format: String(localized: "Inactive interfaces (%lld)"),
                                        inactiveInterfaces.count)
                                )
                                .font(.caption.weight(.medium))
                                Spacer()
                            }
                            .foregroundColor(.secondary)
                        } content: {
                            VStack(spacing: DesignToken.Spacing.micro) {
                                ForEach(inactiveInterfaces) { item in
                                    CompactInterfaceRow(interface: item)
                                }
                            }
                        }
                        .padding(.horizontal, DesignToken.Spacing.hairline)
                    }
                }
            }
            .padding(DesignToken.Spacing.card)
        }
        .background(Color(nsColor: .controlBackgroundColor))
        .task {
            if interfaces.report.interfaces.isEmpty {
                await interfaces.refresh()
            }
            while !Task.isCancelled {
                if interfaces.autoRefresh {
                    await interfaces.refresh()
                }
                try? await Task.sleep(nanoseconds: 8_000_000_000)
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: DesignToken.Spacing.compact) {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                Text("Network interfaces")
                    .font(.headline)
                Text(
                    interfaces.hasScanned
                        ? String(
                            format: String(localized: "%lld up · %lld tunnels · updated %@"),
                            interfaces.report.upCount,
                            interfaces.report.tunnelCount,
                            interfaces.lastUpdatedText)
                        : String(localized: "Not scanned yet")
                )
                .font(.caption2)
                .foregroundColor(.secondary)
            }
            Spacer()
            Toggle("Auto-refresh", isOn: $interfaces.autoRefresh)
                .toggleStyle(.switch)
                .controlSize(.small)
            Button {
                Task { await interfaces.refresh() }
            } label: {
                if interfaces.isScanning {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "arrow.clockwise")
                }
            }
            .controlSize(.small)
            .disabled(interfaces.isScanning)
            .help("Refresh")
            .accessibilityLabel("Refresh interfaces")
            Button {
                interfaces.copyReport()
            } label: {
                Image(systemName: "doc.on.doc")
            }
            .controlSize(.small)
            .help("Copy interface report")
            .accessibilityLabel("Copy interface report")
        }
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundColor(.secondary)
            .textCase(.uppercase)
            .tracking(0.4)
    }

    private var emptyState: some View {
        VStack(spacing: DesignToken.Spacing.medium) {
            Image(systemName: "network.slash")
                .font(Theme.Typography.emptyStateIcon)
                .foregroundColor(Theme.Surface.emptyStateGlyph)
            Text("No interfaces found")
                .font(.headline)
            Text("LanFi could not enumerate BSD network interfaces.")
                .font(.caption)
                .foregroundColor(.secondary)
            Button("Scan Again") { Task { await interfaces.refresh() } }
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity)
        .padding(DesignToken.Spacing.emptyState)
    }
}

// MARK: - Primary interface

private struct PrimaryInterfaceCard: View {
    @Environment(\.colorSchemeContrast) private var contrast
    let interface: SystemInterface
    let report: InterfacesReport

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.compact) {
            HStack(spacing: DesignToken.Spacing.small) {
                Image(systemName: interface.kind.systemImage)
                    .font(.system(size: 18))
                    .foregroundColor(interface.isUp ? .accentColor : .secondary)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                    HStack(spacing: DesignToken.Spacing.micro) {
                        Text(interface.displayName)
                            .font(.headline)
                            .lineLimit(1)
                        Text(interface.kind.title)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    Text(interface.bsdName)
                        .font(.caption2.monospaced())
                        .foregroundColor(.secondary)
                }
                Spacer()
                statusPill
            }

            HStack(alignment: .firstTextBaseline, spacing: DesignToken.Spacing.compact) {
                Text(ipv4Text)
                    .font(.system(size: 22, weight: .semibold, design: .monospaced))
                    .textSelection(.enabled)
                if let ipv6 = interface.primaryIPv6 {
                    Text(ipv6)
                        .font(.caption2.monospaced())
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                }
                Spacer()
            }

            Divider()

            LazyVGrid(
                columns: [GridItem(.adaptive(minimum: 170), spacing: DesignToken.Spacing.compact)],
                alignment: .leading,
                spacing: DesignToken.Spacing.micro
            ) {
                fact("Router", report.router ?? interface.router ?? "—")
                fact("DNS", report.dnsServers.first ?? interface.dnsServers.first ?? "—")
                if let wifi = interface.wifiSummary {
                    fact("Wi-Fi", wifi)
                }
                if let security = interface.security {
                    fact("Security", security)
                }
                fact("MAC", interface.macAddress ?? "—")
                fact(
                    "Link",
                    [interface.mtu.map { "MTU \($0)" }, interface.speedLabel]
                        .compactMap { $0 }.joined(separator: " · "))
                fact("Traffic", "RX \(interface.rxLabel) · TX \(interface.txLabel)")
                if interface.rxErrors + interface.txErrors > 0 {
                    fact("Errors", "\(interface.rxErrors + interface.txErrors)")
                }
            }
        }
        .padding(DesignToken.Spacing.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCardSurface(
            tint: .blue, strokeWidth: contrast == .increased ? 2 : Theme.Stroke.hairline
        )
        .accessibilityElement(children: .combine)
    }

    private var ipv4Text: String {
        guard let address = interface.primaryIPv4 else { return "—" }
        return "\(address)/\(interface.ipv4.first?.prefixLength ?? 0)"
    }

    private var statusPill: some View {
        Text(interface.statusLabel)
            .font(.caption2.weight(.semibold))
            .foregroundColor(interface.isUp ? .green : .secondary)
            .padding(.horizontal, DesignToken.Spacing.small)
            .padding(.vertical, DesignToken.Spacing.hairline)
            .background(
                (interface.isUp ? Color.green : Color.secondary).opacity(0.10),
                in: Capsule())
    }

    private func fact(_ label: LocalizedStringKey, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: DesignToken.Spacing.tight) {
            Text(label)
                .font(.caption2)
                .foregroundColor(.secondary)
                .frame(width: 58, alignment: .leading)
            Text(value.isEmpty ? "—" : TechnicalLocalizer.localize(value))
                .font(.caption2)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Secondary interfaces

private struct CompactInterfaceRow: View {
    let interface: SystemInterface
    @State private var isExpanded = false

    var body: some View {
        AppDisclosureGroup(isExpanded: $isExpanded) {
            HStack(spacing: DesignToken.Spacing.micro) {
                Image(systemName: interface.kind.systemImage)
                    .font(.caption)
                    .foregroundColor(interface.isUp ? .accentColor : .secondary)
                    .frame(width: DesignToken.Layout.rowIconSlot)
                Text(interface.displayName)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                Text(interface.kind.title)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                if interface.isPrimary {
                    Text("PRIMARY")
                        .font(.system(size: 7, weight: .bold))
                        .foregroundColor(.blue)
                        .padding(.horizontal, DesignToken.Spacing.tight)
                        .padding(.vertical, DesignToken.Spacing.hairline)
                        .background(Color.blue.opacity(0.12), in: Capsule())
                }
                Spacer(minLength: 8)
                Text(shortAddress)
                    .font(.caption2.monospaced())
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                Circle()
                    .fill(interface.isUp ? Color.green : Color.secondary.opacity(0.4))
                    .frame(width: DesignToken.Layout.statusDot, height: DesignToken.Layout.statusDot)
            }
            .contentShape(Rectangle())
        } content: {
            InterfaceFacts(interface: interface)
        }
        .padding(.horizontal, DesignToken.Spacing.compact)
        .padding(.vertical, DesignToken.Spacing.small)
        .background(
            Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: DesignToken.Radius.control)
        )
        .overlay(
            RoundedRectangle(cornerRadius: DesignToken.Radius.control)
                .stroke(DesignToken.Surface.border, lineWidth: DesignToken.Stroke.hairline))
    }

    private var shortAddress: String {
        if let ipv4 = interface.primaryIPv4 {
            return ipv4
        }
        if let ipv6 = interface.primaryIPv6 {
            return String(ipv6.prefix(18)) + (ipv6.count > 18 ? "…" : "")
        }
        return interface.statusLabel
    }
}

private struct InterfaceFacts: View {
    let interface: SystemInterface

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
            fact("Type", interface.kind.title)
            fact("MAC", interface.macAddress ?? "—")
            fact(
                "IPv4",
                interface.ipv4.map { "\($0.address)/\($0.prefixLength ?? 0)" }
                    .joined(separator: ", "))
            if !interface.ipv6.isEmpty {
                fact("IPv6", interface.ipv6.prefix(2).map(\.address).joined(separator: ", "))
            }
            fact(
                "MTU / speed",
                [interface.mtu.map(String.init), interface.speedLabel]
                    .compactMap { $0 }.joined(separator: " · "))
            fact("Traffic", "RX \(interface.rxLabel) · TX \(interface.txLabel)")
            if let wifi = interface.wifiSummary {
                fact("Wi-Fi", wifi)
            }
            if let security = interface.security {
                fact("Security", security)
            }
            if interface.rxErrors + interface.txErrors > 0 {
                fact("Errors", "\(interface.rxErrors + interface.txErrors)")
            }
        }
    }

    private func fact(_ label: LocalizedStringKey, _ value: String) -> some View {
        HStack(alignment: .top, spacing: DesignToken.Spacing.micro) {
            Text(label)
                .font(.caption2)
                .foregroundColor(.secondary)
                .frame(width: 66, alignment: .leading)
            Text(value.isEmpty ? "—" : TechnicalLocalizer.localize(value))
                .font(.caption2)
                .lineLimit(2)
                .truncationMode(.middle)
                .textSelection(.enabled)
            Spacer(minLength: 0)
        }
    }
}
