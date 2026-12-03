import SwiftUI

/// The confirmation strip both rule-driven toolkit screens show after a rule
/// is added. It was copied verbatim into Process Traffic and Open Connections;
/// one banner keeps the wording, the icon and the dismiss affordance identical.
struct RuleNoticeBanner: View {
    let text: String
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: DesignToken.Spacing.small) {
            Image(systemName: "checkmark.shield.fill")
                .foregroundColor(AppPalette.info)
            Text(text).font(.caption)
            Spacer()
            AppButton("Dismiss", tone: .quiet, action: dismiss)
                .font(.caption2)
        }
        .padding(DesignToken.Spacing.compact)
        .background(
            DesignToken.Surface.accentFill,
            in: RoundedRectangle(cornerRadius: DesignToken.Radius.control))
    }
}
