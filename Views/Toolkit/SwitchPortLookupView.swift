import LanFiCore
import SwiftUI

/// G15: asks a switch where a scanned MAC was learned. The sheet reads only —
/// BRIDGE-MIB/Q-BRIDGE forwarding tables and LLDP neighbours — and keeps the
/// community or the SNMPv3 credentials in memory for this one read.
struct SwitchPortLookupView: View {
    let device: LANDevice?
    let gateway: String?
    let onResult: (SwitchPath, SwitchInventory, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var host: String
    @State private var community = "public"
    @State private var useV3 = false
    @State private var v3User = ""
    @State private var v3Level: SNMPSecurityLevel = .authPriv
    @State private var v3Auth: SNMPAuthProtocol = .sha256
    @State private var v3AuthPassword = ""
    @State private var v3Privacy: SNMPPrivProtocol = .aes128
    @State private var v3PrivacyPassword = ""
    @State private var isReading = false
    @State private var inventory: SwitchInventory?
    @State private var path: SwitchPath?
    @State private var errorMessage: String?
    @State private var onlyThisDevice: Bool

    init(
        device: LANDevice?, gateway: String?,
        onResult: @escaping (SwitchPath, SwitchInventory, String) -> Void
    ) {
        self.device = device
        self.gateway = gateway
        self.onResult = onResult
        _host = State(initialValue: gateway ?? "")
        _onlyThisDevice = State(initialValue: device?.mac != nil)
    }

    private var presentation: SwitchLookupPresentation {
        SwitchLookupPresentation(
            device: device, host: host, inventory: inventory, path: path,
            errorMessage: errorMessage, isReading: isReading,
            onlyThisDevice: onlyThisDevice)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.large) {
            AppSheetHeader(
                icon: "switch.2",
                title: "Switch port lookup",
                subtitle:
                    "Map a MAC from this scan to the switch port and VLAN it was learned on. Read-only SNMP v2c or v3; the community and the SNMPv3 passwords are used for this read and are never stored."
            ) {
                Button("Close") { dismiss() }
            }
            ScrollView {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.large) {
                    form
                    if let errorMessage {
                        ToolkitErrorBanner(message: errorMessage)
                    }
                    switch presentation.outcome {
                    case .idle, .unavailable:
                        EmptyView()
                    case .reading:
                        HStack(spacing: DesignToken.Spacing.small) {
                            ProgressView().controlSize(.small)
                            Text("Reading the switch…")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    case .emptyForwardingTable:
                        AppCard {
                            Text(
                                "The switch answered, but its forwarding table is empty. It has not learned any MAC addresses yet."
                            )
                            .font(.caption)
                            .foregroundColor(.secondary)
                        }
                    case .noDevice, .noMAC, .notFound, .found:
                        resultCard(presentation)
                    }
                }
            }
        }
        .appSheet(width: DesignToken.Layout.sheetWidthWide, minHeight: 460)
    }

    private var form: some View {
        AppCard {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                SectionLabel("Switch")
                HStack(spacing: DesignToken.Spacing.small) {
                    TextField("Switch address", text: $host)
                        .textFieldStyle(.roundedBorder)
                    Picker("Version", selection: $useV3) {
                        Text("v2c").tag(false)
                        Text("v3").tag(true)
                    }
                    .labelsHidden()
                    .frame(width: DesignToken.Layout.controlWidthSmall)
                    if useV3 {
                        TextField("User name", text: $v3User)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: DesignToken.Layout.controlWidthComfortable)
                    } else {
                        SecureField("Community", text: $community)
                            .textFieldStyle(.roundedBorder)
                            .frame(width: DesignToken.Layout.controlWidthComfortable)
                    }
                    AppButton(
                        "Read switch", systemImage: "arrow.down.doc", tone: .primary,
                        isBusy: isReading, isEnabled: canRead
                    ) {
                        read()
                    }
                }
                if useV3 {
                    HStack(spacing: DesignToken.Spacing.small) {
                        Picker("Security level", selection: $v3Level) {
                            ForEach(SNMPSecurityLevel.allCases) { level in
                                Text(level.title).tag(level)
                            }
                        }
                        .frame(width: 260)
                        Picker("Auth protocol", selection: $v3Auth) {
                            ForEach(SNMPAuthProtocol.allCases) { proto in
                                Text(proto.title).tag(proto)
                            }
                        }
                        .frame(width: 200)
                        .disabled(!v3Level.authenticates)
                    }
                    HStack(spacing: DesignToken.Spacing.small) {
                        SecureField("Auth password", text: $v3AuthPassword)
                            .textFieldStyle(.roundedBorder)
                            .disabled(!v3Level.authenticates)
                        Picker("Privacy protocol", selection: $v3Privacy) {
                            ForEach(SNMPPrivProtocol.allCases) { proto in
                                Text(proto.title).tag(proto)
                            }
                        }
                        .frame(width: 200)
                        .disabled(!v3Level.encrypts)
                        SecureField("Privacy password", text: $v3PrivacyPassword)
                            .textFieldStyle(.roundedBorder)
                            .disabled(!v3Level.encrypts)
                    }
                    Text(
                        "USM stays in memory for this read, like the v2c community. Passwords need at least 8 characters."
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                Text(
                    "Reads the BRIDGE-MIB and Q-BRIDGE forwarding tables plus LLDP neighbours. Nothing is written to the switch."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                if let device {
                    Text(
                        String(
                            format: String(localized: "Looking for %@ (%@)"),
                            device.displayName, device.mac ?? device.ip)
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                }
            }
        }
    }

    private func resultCard(_ presentation: SwitchLookupPresentation) -> some View {
        guard let inventory else { return AnyView(EmptyView()) }
        let rows = presentation.entries
        return AnyView(
            AppCard {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
                    HStack {
                        SectionLabel("Forwarding table")
                        Spacer()
                        StatusPill(
                            text: presentation.forwardingSummary ?? "—",
                            tone: forwardingTone(presentation.outcome))
                    }
                    switch presentation.outcome {
                    case .found(let details):
                        Text(details.headline)
                            .font(.callout.weight(.semibold))
                            .textSelection(.enabled)
                        if let vlan = details.entry.vlan {
                            Text(
                                String(
                                    format: String(localized: "VLAN: %lld"), vlan)
                            )
                            .font(.caption)
                        } else {
                            Text("VLAN: —")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        if details.entry.vlan == nil || details.vlanName == nil {
                            Text("The switch did not report a VLAN name.")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                        if let uplink = details.uplink {
                            Text(String(format: String(localized: "Uplink: %@"), uplink))
                                .font(.caption)
                        } else {
                            Text("Uplink: — (no LLDP neighbour reported)")
                                .font(.caption2)
                                .foregroundColor(.secondary)
                        }
                        if let neighbour = details.neighbourDetail {
                            Text(neighbour)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .textSelection(.enabled)
                        }
                        ForEach(details.notes, id: \.self) { note in
                            Text(note)
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        followUplinkRow
                        Toggle("Only this device", isOn: $onlyThisDevice)
                            .toggleStyle(.switch)
                            .controlSize(.small)
                    case .notFound(let host):
                        Text(
                            host.map {
                                String(
                                    format: String(
                                        localized:
                                            "Not in the forwarding table of %@. It may be behind another switch, on Wi-Fi, or silent right now."
                                    ), $0)
                            }
                                ?? String(
                                    localized:
                                        "Not in this switch's forwarding table. It may be behind another switch, on Wi-Fi, or silent right now."
                                )
                        )
                        .font(.caption)
                        .foregroundColor(.secondary)
                    case .noMAC:
                        Text("This device has no MAC address, so it cannot be placed on a port.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    case .noDevice:
                        Text("No device is selected, so there is no MAC address to look up.")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    default:
                        EmptyView()
                    }
                    if rows.isEmpty {
                        Text("No forwarding entry matches this device.")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    } else {
                        AppTable(
                            columns: columns(inventory), rows: rows, initialKey: "port"
                        )
                        .frame(height: ToolkitTableHeight.rows(rows.count, row: 26))
                    }
                }
            })
    }

    private func forwardingTone(_ outcome: SwitchLookupOutcome) -> StatusTone {
        switch outcome {
        case .found: return .good
        case .unavailable: return .bad
        case .emptyForwardingTable, .notFound, .noMAC, .noDevice: return .warning
        default: return .neutral
        }
    }

    /// The device sits on a port with another switch behind it, so the edge
    /// port is on that switch. It is followed only when LLDP advertised an
    /// address to read; otherwise the sheet says what to type instead of
    /// guessing a name.
    @ViewBuilder
    private var followUplinkRow: some View {
        if let hop = path?.pendingHop {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                if let path, path.steps.count > 1 {
                    Text(path.text)
                        .font(.caption)
                        .textSelection(.enabled)
                }
                if let address = hop.managementAddress {
                    AppButton(
                        "Read next switch at \(address)",
                        systemImage: "arrow.turn.down.right", tone: .quiet,
                        isBusy: isReading, isEnabled: !isReading
                    ) {
                        host = address
                        read(after: path)
                    }
                } else {
                    Text(
                        "This switch did not advertise a management address for its uplink. Enter the next switch's address above and read again."
                    )
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func columns(_ inventory: SwitchInventory) -> [AppTableColumn<SwitchPortEntry>] {
        [
            AppTableColumn(
                id: "port", title: "Port", minWidth: 130,
                value: { .text($0.portLabel) }
            ) { entry in
                Text(entry.portLabel)
                    .font(.caption.monospaced())
                    .lineLimit(1)
            },
            AppTableColumn(
                id: "vlan", title: "VLAN", minWidth: 60,
                value: { .number($0.vlan) }
            ) { entry in
                Text(entry.vlan.map(String.init) ?? "—")
                    .font(.caption.monospacedDigit())
                    .foregroundColor(.secondary)
            },
            AppTableColumn(
                id: "mac", title: "MAC address", minWidth: 150,
                value: { .text($0.mac) }
            ) { entry in
                Text(entry.mac)
                    .font(.caption.monospaced())
                    .lineLimit(1)
            },
            AppTableColumn(
                id: "uplink", title: "Uplink", minWidth: 150,
                value: { .text(inventory.uplinkDescription(for: $0)) }
            ) { entry in
                Text(inventory.uplinkDescription(for: entry) ?? "—")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
            },
        ]
    }

    private var v3Credentials: SNMPv3Credentials {
        SNMPv3Credentials(
            userName: v3User, securityLevel: v3Level, authProtocol: v3Auth,
            authPassword: v3AuthPassword, privacyProtocol: v3Privacy,
            privacyPassword: v3PrivacyPassword)
    }

    private var canRead: Bool {
        guard !isReading, !host.isEmpty else { return false }
        return useV3 ? v3Credentials.isValid : !community.isEmpty
    }

    /// Reads the switch in the address field. `after` carries the path so far
    /// when this read follows an uplink, so the answer is appended instead of
    /// starting a new path.
    private func read(after previous: SwitchPath? = nil) {
        guard !isReading else { return }
        errorMessage = nil
        inventory = nil
        path = previous
        let address = host.trimmingCharacters(in: .whitespaces)
        if useV3, let problem = v3Credentials.problem {
            errorMessage = problem
            return
        }
        isReading = true
        let credentials = v3Credentials
        let community = community
        Task {
            do {
                let service = SwitchInventoryService()
                let read =
                    try await useV3
                    ? service.read(host: address, credentials: credentials)
                    : service.read(host: address, community: community)
                inventory = read
                var updated = previous ?? SwitchPath(mac: device?.mac ?? "")
                if let mac = device?.mac,
                    let step = SwitchPathResolver.step(mac: mac, in: read, host: address)
                {
                    updated = updated.appending(step)
                }
                path = updated
                onResult(updated, read, address)
            } catch {
                inventory = nil
                path = nil
                errorMessage = String(format: String(localized: "Lookup failed: %@"), error.localizedDescription)
            }
            isReading = false
        }
    }
}
