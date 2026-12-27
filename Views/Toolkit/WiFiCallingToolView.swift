import SwiftUI
import LanFiCore

/// G17: ask the network one concrete question — does it resolve the carrier's
/// ePDG? A resolution is necessary for Wi-Fi Calling and its absence explains a
/// lot of “calls won't start on this Wi-Fi” cases, but IKEv2 on UDP 500/4500 can
/// still be blocked, so the copy never claims the call would work.
struct WiFiCallingToolView: View {
    @ObservedObject var model: WiFiCallingToolModel

    private var presentation: WiFiCallingResultPresentation {
        model.resultPresentation
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: DesignToken.Spacing.section) {
                pageHeader
                form
                if model.resultCarrier != nil || !model.results.isEmpty || model.checkedAt != nil {
                    resultCard
                }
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
            if let problem = model.carrierProblem {
                Text(problem)
                    .font(.caption2)
                    .foregroundColor(AppPalette.warning)
                    .fixedSize(horizontal: false, vertical: true)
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
                    .disabled(model.isChecking || model.carrier == nil || model.carrierProblem != nil)
                if model.isChecking { ProgressView().controlSize(.small) }
                if model.resultCarrier != nil {
                    Button("Copy") {
                        Clipboard.copy(WiFiCallingCopy.document(for: presentation).text)
                    }
                    .buttonStyle(.bordered)
                }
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
            if let carrier = presentation.carrier {
                HStack(alignment: .top, spacing: DesignToken.Spacing.tight) {
                    VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                        Text(verbatim: presentation.carrierDisplayLabel ?? carrier.label)
                            .font(.caption.monospaced())
                            .fixedSize(horizontal: false, vertical: true)
                        LabeledContent("MCC", value: carrier.mcc)
                            .font(.caption2)
                        LabeledContent("MNC", value: carrier.mnc)
                            .font(.caption2)
                    }
                    Spacer()
                    if let checkedAt = presentation.checkedAt {
                        Text(checkedAt.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
            }
            Text(verbatim: presentation.summary)
                .font(.caption.weight(.medium))
                .foregroundColor(toneColor(presentation.tone))
                .fixedSize(horizontal: false, vertical: true)
            if model.resultIsForAnotherCarrier {
                Text("This result is for the carrier above, not the current selection.")
                    .font(.caption2)
                    .foregroundColor(AppPalette.warning)
                    .fixedSize(horizontal: false, vertical: true)
            }
            ForEach(presentation.results) { result in
                VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
                    HStack(spacing: DesignToken.Spacing.micro) {
                        Image(
                            systemName: result.status == .resolved
                                ? "checkmark.circle.fill" : "xmark.circle.fill"
                        )
                        .foregroundColor(toneColor(presentation.statusTone(for: result)))
                        .font(.caption)
                        Text(result.host)
                            .font(.caption.monospaced())
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Text(verbatim: presentation.statusLabel(for: result))
                            .font(.caption2)
                            .foregroundColor(toneColor(presentation.statusTone(for: result)))
                        Text("\(result.elapsedMilliseconds) ms")
                            .font(.caption2.monospacedDigit())
                            .foregroundColor(.secondary)
                    }
                    if result.status == .resolved {
                        Text(result.addresses.joined(separator: " · "))
                            .font(.caption2.monospaced())
                            .foregroundColor(.secondary)
                            .textSelection(.enabled)
                            .fixedSize(horizontal: false, vertical: true)
                    } else if let error = result.error {
                        Text(verbatim: error).font(.caption2).foregroundColor(AppPalette.warning)
                    }
                }
                .padding(.vertical, DesignToken.Spacing.hairline)
            }
            if presentation.anyResolved {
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

    private func toneColor(_ value: WiFiCallingOutcomeTone) -> Color {
        switch value {
        case .neutral: return .secondary
        case .good: return AppPalette.ok
        case .warning: return AppPalette.warning
        case .bad: return AppPalette.danger
        }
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
