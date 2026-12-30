import SwiftUI
import LanFiCore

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
                if let error = interfaces.errorMessage {
                    ToolkitErrorBanner(message: error)
                }
                if !interfaces.hasScanned {
                    ProgressView().accessibilityLabel("Scanning…")
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, Theme.Spacing.section)
                } else if interfaces.report.interfaces.isEmpty {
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
        .background(Theme.Surface.panel)
        .task {
            #if DEBUG
                if DemoData.isEnabled { return }
            #endif
            if !interfaces.hasScanned || interfaces.autoRefresh {
                await interfaces.refresh()
            }
            while !Task.isCancelled {
                do {
                    try await Task.sleep(nanoseconds: 8_000_000_000)
                } catch { return }
                if interfaces.autoRefresh { await interfaces.refresh() }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: DesignToken.Spacing.compact) {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                Text("Network interfaces")
                    .font(Theme.Typography.cardTitle)
                Text(
                    interfaces.hasScanned
                        ? String(
                            format: String(localized: "%lld up · %lld tunnels · updated %@"),
                            interfaces.report.upCount,
                            interfaces.report.tunnelCount,
                            interfaces.lastUpdatedText)
                        : String(localized: "Scanning…")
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
                if interfaces.isScanning && interfaces.hasScanned {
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
            .disabled(interfaces.report.interfaces.isEmpty)
            .help("Copy interface report")
            .accessibilityLabel("Copy interface report")
        }
    }

    private func sectionLabel(_ text: String) -> some View {
        Text(text).appSectionLabel()
    }

    private var emptyState: some View {
        AppEmptyState(
            icon: "network.slash",
            title: Text("No interfaces found"),
            message: Text("LanFi could not enumerate BSD network interfaces."),
            actions: {
                AppButton("Scan Again", tone: .primary) {
                    Task { await interfaces.refresh() }
                }
            }
        )
        .frame(maxWidth: .infinity)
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
                    .font(Theme.Typography.rowGlyph)
                    .foregroundColor(interface.isUp ? .accentColor : .secondary)
                    .frame(width: 24)
                VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                    HStack(spacing: DesignToken.Spacing.micro) {
                        Text(interface.displayName)
                            .font(Theme.Typography.cardTitle)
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
                    .font(Theme.Typography.codeLarge)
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
            tint: AppPalette.info, strokeWidth: contrast == .increased ? 2 : Theme.Stroke.hairline
        )
        .accessibilityElement(children: .combine)
    }

    private var ipv4Text: String {
        guard let address = interface.primaryIPv4 else { return "—" }
        return "\(address)/\(interface.ipv4.first?.prefixLength ?? 0)"
    }

    private var statusPill: some View {
        AppBadge(
            text: interface.statusLabel,
            color: interface.isUp ? AppPalette.ok : .secondary,
            style: .pill)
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
                    AppBadge(text: "PRIMARY", color: AppPalette.info, style: .pill)
                }
                Spacer(minLength: 8)
                Text(shortAddress)
                    .font(.caption2.monospaced())
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                Circle()
                    .fill(interface.isUp ? AppPalette.ok : DesignToken.Surface.inactive)
                    .frame(width: DesignToken.Layout.statusDot, height: DesignToken.Layout.statusDot)
            }
            .contentShape(Rectangle())
        } content: {
            InterfaceFacts(interface: interface)
        }
        .padding(.horizontal, DesignToken.Spacing.compact)
        .padding(.vertical, DesignToken.Spacing.small)
        .background(
            Theme.Surface.panel, in: RoundedRectangle(cornerRadius: DesignToken.Radius.control)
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
