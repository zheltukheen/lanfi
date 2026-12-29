import SwiftUI
import LanFiCore

/// One rule-action list, rendered both as the in-cell shield menu and as the
/// flat right-click items in Sockets and Traffic.
struct ConnectionRuleActions: View {
    let target: ConnectionRuleActionTarget
    @ObservedObject var rules: ConnectionRulesModel
    let onDraft: (BlockRuleDraft) -> Void
    let onNotice: (String) -> Void

    var body: some View {
        Button("Create rule…") {
            onDraft(
                BlockRuleDraft(
                    scope: target.preferredScope, value: target.preferredValue,
                    note: target.note))
        }
        Divider()
        Button("Block application “\(target.application)”…") {
            propose(.application, target.application)
        }
        Button("Block process “\(target.process)”…") { propose(.process, target.process) }
        if let pid = target.pid {
            Button("Block PID \(pid)…") { propose(.pid, "\(pid)") }
        }
        if let port = target.port {
            Button("Block port \(port)…") { propose(.port, port) }
        }
        if let host = target.host {
            Button("Block host \(host)…") { propose(.remoteHost, host) }
        }
        if let user = target.user {
            Button("Block user “\(user)”…") { propose(.user, user) }
        }
    }

    /// A context-menu action opens the editor with the value filled in. The
    /// rule is written only after the explicit Save in that sheet, and the
    /// sheet stays open with the error when the store refuses the write.
    private func propose(_ scope: BlockRuleScope, _ value: String) {
        onDraft(
            BlockRuleDraft(
                scope: scope, value: value,
                note: target.note.isEmpty ? nil : target.note))
    }
}

/// The shield that opens the same rule actions inline in a table row. The
/// label, help and menu style live here so Sockets and Traffic cannot render
/// two different buttons for one action.
struct RuleShieldMenu<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        Menu {
            content
        } label: {
            Image(systemName: "shield")
        }
        .appMenuStyle()
        .menuIndicator(.hidden)
        .help(RuleEnforcement.advisory.menuHelp)
        .accessibilityLabel(RuleEnforcement.advisory.menuHelp)
    }
}

/// The match banner both rule-driven screens show: how many rows a rule marks,
/// one explanation line and the terminate action. The count noun differs, so
/// the caller passes the finished title.
struct RuleMatchBanner: View {
    let title: String
    let message: String
    let terminate: () -> Void

    var body: some View {
        AppBanner(
            Text(verbatim: message),
            title: Text(verbatim: title),
            tone: .warning,
            icon: "shield.lefthalf.filled",
            actions: {
                AppButton("Terminate matches", action: terminate)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
            }
        )
    }
}

/// The one badge every rule surface shows. It reads `RuleEnforcement`, so the
/// Rules tab and the editor cannot drift apart in wording or colour.
struct RuleEnforcementBadge: View {
    let enforcement: RuleEnforcement

    var body: some View {
        AppBadge(text: enforcement.title, color: AppPalette.info, style: .pill)
            .help(enforcement.summary)
    }
}

/// The confirmation strip both rule-driven toolkit screens show after a rule
/// is added. It was copied verbatim into Process Traffic and Open Connections;
/// one banner keeps the wording, the icon and the dismiss affordance identical.
struct RuleNoticeBanner: View {
    let text: String
    let dismiss: () -> Void

    var body: some View {
        AppBanner(
            Text(verbatim: text),
            tone: .success,
            icon: "checkmark.shield.fill",
            actions: {
                AppButton("Dismiss", tone: .quiet, action: dismiss)
                    .font(.caption2)
            }
        )
    }
}
