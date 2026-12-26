import SwiftUI

/// The window as it exists before the workspace can be built.
///
/// A cold start constructs several view models, opens the stores and starts the
/// capture sessions before the toolkit has anything to draw. Painting the
/// window and the brand on the first update means the launch reads as
/// "opening" instead of as nothing happening; the workspace replaces this view
/// on the next update.
struct StartupShellView: View {
    var body: some View {
        VStack(spacing: Theme.Spacing.medium) {
            Image(systemName: "wifi.circle")
                .font(Theme.Typography.emptyStateIcon)
                .foregroundStyle(.secondary)
            Text("Starting LanFi...")
                .font(Theme.Typography.caption)
                .foregroundStyle(.secondary)
            Text("Loading local data")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.Surface.window)
        .accessibilityElement(children: .combine)
    }
}
