import SwiftUI
import LanFiCore

/// G17: ask the network one concrete question — does it resolve the carrier's
/// ePDG? A resolution is necessary for Wi-Fi Calling and its absence explains a
/// lot of “calls won't start on this Wi-Fi” cases, but IKEv2 on UDP 500/4500 can
/// still be blocked, so the copy never claims the call would work.
struct WiFiCallingToolView: View {
    @ObservedObject var model: WiFiCallingToolModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.section) {
                pageHeader
                form
                if !model.results.isEmpty { resultCard }
                footer
            }
            .padding(DesignToken.Spacing.section)
            .frame(maxWidth: 720, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var pageHeader: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
            Text("Wi-Fi Calling").font(Theme.Typography.pageTitle)
            Text(
                "Checks whether this network resolves your carrier's ePDG — the gateway Wi-Fi Calling connects to. A blocked lookup is usually split-horizon DNS, a VPN or a firewall; call quality is not tested."
            )
            .font(.caption)
            .foregroundColor(.secondary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var form: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            Toggle("Custom MCC / MNC", isOn: $model.useCustom)
                .toggleStyle(.switch)
                .controlSize(.small)
                .disabled(model.isChecking)
            if model.useCustom {
                HStack(spacing: DesignToken.Spacing.small) {
                    TextField("MCC", text: $model.customMCC)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 90)
                        .disabled(model.isChecking)
                    TextField("MNC", text: $model.customMNC)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 90)
                        .disabled(model.isChecking)
                    if model.customCarrier == nil, !model.customMCC.isEmpty || !model.customMNC.isEmpty {
                        Text("MCC is three digits, MNC two or three.")
                            .font(.caption2)
                            .foregroundColor(AppPalette.warning)
                    }
                }
            } else {
                Picker("Carrier", selection: $model.presetID) {
                    ForEach(WiFiCallingCarrier.presets) { item in
                        Text(item.label).tag(item.id)
                    }
                }
                .frame(maxWidth: 380)
                .disabled(model.isChecking)
            }
            if let carrier = model.carrier {
                Text(carrier.hosts.joined(separator: "\n"))
                    .font(.caption2.monospaced())
                    .foregroundColor(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: DesignToken.Spacing.small) {
                Button(model.isChecking ? "Checking…" : "Check ePDG") { model.check() }
                    .buttonStyle(.borderedProminent)
                    .disabled(model.isChecking || model.carrier == nil)
                if model.isChecking { ProgressView().controlSize(.small) }
            }
            if let errorMessage = model.errorMessage {
                Text(errorMessage).font(.caption).foregroundColor(AppPalette.danger)
            }
        }
        .padding(DesignToken.Spacing.card)
        .appCardSurface()
    }

    private var resultCard: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            if let carrier = model.resultCarrier {
                HStack(spacing: DesignToken.Spacing.tight) {
                    Text(carrier.label)
                        .font(.caption.monospaced())
                    Spacer()
                    if let checkedAt = model.checkedAt {
                        Text(checkedAt.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
            }
            ForEach(model.results) { result in
                VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                    HStack(spacing: DesignToken.Spacing.micro) {
                        Image(
                            systemName: result.resolved
                                ? "checkmark.circle.fill" : "xmark.circle.fill"
                        )
                        .foregroundColor(result.resolved ? AppPalette.ok : AppPalette.danger)
                        .font(.caption)
                        Text(result.host)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                        Spacer()
                        Text("\(result.elapsedMilliseconds) ms")
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(.secondary)
                    }
                    if result.resolved {
                        Text(result.addresses.joined(separator: " · "))
                            .font(.caption2.monospaced())
                            .foregroundColor(.secondary)
                            .textSelection(.enabled)
                    } else if let error = result.error {
                        Text(error).font(.caption2).foregroundColor(AppPalette.warning)
                    }
                }
                .padding(.vertical, DesignToken.Spacing.hairline)
            }
            if let first = model.results.first, first.resolved {
                Text(
                    "The name resolves, so the DNS half of Wi-Fi Calling is in place. The carrier can still block IKEv2 on UDP 500/4500."
                )
                .font(.caption2)
                .foregroundColor(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(DesignToken.Spacing.card)
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCardSurface()
    }

    private var footer: some View {
        Text(
            "Names follow 3GPP TS 23.003: epdg.epc.mnc<MNC>.mcc<MCC>.pub.3gppnetwork.org, with the MNC zero-padded to three digits. Nothing is sent to the carrier beyond a DNS lookup."
        )
        .font(.caption2)
        .foregroundColor(.secondary)
        .fixedSize(horizontal: false, vertical: true)
    }
}
