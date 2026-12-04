import SwiftUI

// MARK: - Surfaces

struct ToolkitCard<Content: View>: View {
    private let content: Content
    private let padding: CGFloat

    init(padding: CGFloat = Theme.Spacing.card, @ViewBuilder content: () -> Content) {
        self.padding = padding
        self.content = content()
    }

    /// The toolkit card is the app card: one fill, one radius, one hairline.
    /// Keeping a second recipe here is how the workspace and the toolkit drifted
    /// apart in the first place.
    var body: some View {
        AppCard(padding: padding) { content }
    }
}

// MARK: - Port state

struct ToolkitStateDot: View {
    let state: PortState

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: DesignToken.Layout.statusDot, height: DesignToken.Layout.statusDot)
    }

    private var color: Color {
        switch state {
        case .open: return AppPalette.ok
        case .closed: return AppPalette.danger
        case .filtered: return AppPalette.warning
        }
    }
}

// MARK: - Metrics

struct ToolkitMetric: View {
    let title: LocalizedStringKey
    let value: String
    var tint: Color = .primary

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
            Text(title)
                .font(.caption2)
                .foregroundColor(.secondary)
            Text(value)
                .font(.system(.callout, design: .rounded).weight(.semibold))
                .foregroundColor(tint)
                .textSelection(.enabled)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(title))
        .accessibilityValue(value)
    }
}

// MARK: - Empty and error

struct ToolkitEmptyState: View {
    let icon: String
    let title: LocalizedStringKey
    let message: LocalizedStringKey

    var body: some View {
        VStack(spacing: DesignToken.Spacing.medium) {
            Image(systemName: icon)
                .font(Theme.Typography.emptyStateIcon)
                .foregroundColor(Theme.Surface.emptyStateGlyph)
            Text(title)
                .font(.headline)
            Text(message)
                .font(.caption)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, DesignToken.Layout.emptyStatePadding)
    }
}

struct ToolkitErrorBanner: View {
    let message: String

    var body: some View {
        HStack(alignment: .top, spacing: DesignToken.Spacing.small) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(.orange)
            Text(message)
                .font(.caption)
                .textSelection(.enabled)
            Spacer()
        }
        .padding(DesignToken.Spacing.compact)
        .background(
            DesignToken.Surface.warningFill,
            in: RoundedRectangle(cornerRadius: DesignToken.Radius.control))
    }
}

// MARK: - Chips

/// Compact wrapping list of service/role labels used in device inspectors.
struct ToolkitChips: View {
    let items: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
            ForEach(items, id: \.self) { item in
                Text(item)
                    .font(.caption2)
                    .textSelection(.enabled)
                    .padding(.horizontal, DesignToken.Spacing.small)
                    .padding(.vertical, DesignToken.Spacing.hairline)
                    .background(Color.accentColor.opacity(0.12), in: Capsule())
                    .foregroundColor(.primary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Badges

struct ToolkitTypeBadge: View {
    let text: String
    let color: Color

    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .semibold, design: .rounded))
            .textSelection(.enabled)
            .padding(.horizontal, DesignToken.Spacing.small)
            .padding(.vertical, DesignToken.Spacing.hairline)
            .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: DesignToken.Radius.badge))
            .foregroundColor(color)
    }
}

enum ToolkitTypeColor {
    static func color(for type: DNSRecordType) -> Color {
        switch type {
        case .a: return .blue
        case .aaaa: return .cyan
        case .cname: return .purple
        case .mx: return .pink
        case .txt: return .orange
        case .ns: return .green
        case .soa: return .red
        case .srv: return .indigo
        case .caa: return .brown
        case .ptr: return .teal
        }
    }
}

// MARK: - Tables

/// Consistent table sizing for the toolkit. A table with one row used to
/// collapse to a couple of dozen points, clipping the header and the row, so
/// every table now keeps a readable minimum while still growing with content.
enum ToolkitTableHeight {
    static func rows(
        _ count: Int,
        row: CGFloat = 28,
        header: CGFloat = 34,
        minimum: CGFloat = 190,
        maximum: CGFloat = 520
    ) -> CGFloat {
        max(minimum, min(CGFloat(max(count, 1)) * row + header, maximum))
    }
}

// MARK: - Formatting

enum ToolkitFormat {
    /// `24.3 ms`. One decimal, because a LAN round trip is sub-millisecond and a
    /// whole number hides the difference between two healthy paths.
    static func milliseconds(_ value: Double?) -> String {
        guard let value else { return "—" }
        return String(format: "%.1f ms", value)
    }

    /// `842 Mbps` — a transfer rate the user asked for, or a link rate.
    static func megabitsPerSecond(_ value: Double?) -> String {
        guard let value else { return "—" }
        return String(format: "%.0f Mbps", value)
    }

    /// `318 RPM` — networkQuality's round-trips per minute.
    static func roundTripsPerMinute(_ value: Double?) -> String {
        guard let value else { return "—" }
        return String(format: "%.0f RPM", value)
    }

    static func date(_ value: Date?) -> String {
        guard let value else { return "—" }
        return value.formatted(date: .abbreviated, time: .omitted)
    }

    static func bytes(_ value: Int64) -> String {
        let formatter = ByteCountFormatter()
        formatter.countStyle = .decimal
        return formatter.string(fromByteCount: value)
    }
}
