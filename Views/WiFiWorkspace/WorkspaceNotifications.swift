import AppKit
import SwiftUI

// MARK: - Subviews

struct ErrorBanner: View {
    let message: String
    let onClose: () -> Void
    var body: some View {
        AppBanner(
            Text(verbatim: message),
            tone: .danger,
            icon: "exclamationmark.triangle.fill",
            style: .strip,
            actions: {
                Button(action: onClose) {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Dismiss")
                .accessibilityLabel("Dismiss message")
            }
        )
    }
}
