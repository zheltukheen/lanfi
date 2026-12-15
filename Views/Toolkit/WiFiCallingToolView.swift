import SwiftUI
import LanFiCore

/// G17: ask the network one concrete question — does it resolve the carrier's
/// ePDG? A resolution is necessary for Wi-Fi Calling and its absence explains a
/// lot of “calls won't start on this Wi-Fi” cases, but IKEv2 on UDP 500/4500 can
/// still be blocked, so the copy never claims the call would work.
struct WiFiCallingToolView: View {
    @State private var presetID = WiFiCallingCarrier.presets.first?.id ?? ""
    @State private var useCustom = false
    @State private var customMCC = ""
    @State private var customMNC = ""
    @State private var results: [WiFiCallingDNSResult] = []
    @State private var isChecking = false
    @State private var errorMessage: String?

    private var preset: WiFiCallingCarrier? {
        WiFiCallingCarrier.presets.first { $0.id == presetID }
    }

    private var customCarrier: WiFiCallingCarrier? {
        let mcc = customMCC.trimmingCharacters(in: .whitespaces)
        let mnc = customMNC.trimmingCharacters(in: .whitespaces)
        guard WiFiCallingCarrier.isValid(mcc: mcc, mnc: mnc) else { return nil }
        return WiFiCallingCarrier(
            name: String(localized: "Custom carrier"), country: "—", mcc: mcc, mnc: mnc)
    }

    private var carrier: WiFiCallingCarrier? { useCustom ? customCarrier : preset }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.section) {
                pageHeader
                form
                if !results.isEmpty { resultCard }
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
            Toggle("Custom MCC / MNC", isOn: $useCustom)
                .toggleStyle(.switch)
                .controlSize(.small)
            if useCustom {
                HStack(spacing: DesignToken.Spacing.small) {
                    TextField("MCC", text: $customMCC)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 90)
                    TextField("MNC", text: $customMNC)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 90)
                    if customCarrier == nil, !customMCC.isEmpty || !customMNC.isEmpty {
                        Text("MCC is three digits, MNC two or three.")
                            .font(.caption2)
                            .foregroundColor(AppPalette.warning)
                    }
                }
            } else {
                Picker("Carrier", selection: $presetID) {
                    ForEach(WiFiCallingCarrier.presets) { item in
                        Text(item.label).tag(item.id)
                    }
                }
                .frame(maxWidth: 380)
            }
            if let carrier {
                Text(carrier.hosts.joined(separator: "\n"))
                    .font(.caption2.monospaced())
                    .foregroundColor(.secondary)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            HStack(spacing: DesignToken.Spacing.small) {
                Button(isChecking ? "Checking…" : "Check ePDG") { check() }
                    .buttonStyle(.borderedProminent)
                    .disabled(isChecking || carrier == nil)
                if isChecking { ProgressView().controlSize(.small) }
            }
            if let errorMessage {
                Text(errorMessage).font(.caption).foregroundColor(AppPalette.danger)
            }
        }
        .padding(DesignToken.Spacing.card)
        .appCardSurface()
    }

    private var resultCard: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.small) {
            ForEach(results) { result in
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
            if let first = results.first, first.resolved {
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

    private func check() {
        guard let carrier, !isChecking else { return }
        isChecking = true
        errorMessage = nil
        results = []
        let hosts = carrier.hosts
        Task {
            let found = await WiFiCallingProbe.resolve(hosts: hosts)
            await MainActor.run {
                results = found
                isChecking = false
                if found.allSatisfy({ !$0.resolved }) {
                    errorMessage = String(localized: "No ePDG name resolved on this network.")
                }
            }
        }
    }
}
