import SwiftUI
import LanFiCore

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
            .accessibilityLabel(Text(label))
    }

    private var label: LocalizedStringKey {
        switch state {
        case .open: return "Open"
        case .closed: return "Closed"
        case .filtered: return "Filtered"
        }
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
                .font(Theme.Typography.metricSmall)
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

/// The toolkit's spelling of the app's one empty state. It stays a named type
/// because 27 tools call it with `LocalizedStringKey`; the layout, glyph size
/// and message width now come from `AppEmptyState`.
struct ToolkitEmptyState: View {
    let icon: String
    let title: LocalizedStringKey
    let message: LocalizedStringKey

    var body: some View {
        AppEmptyState(icon: icon, title: Text(title), message: Text(message))
    }
}

struct ToolkitTableEmptyState: View {
    @Binding var search: String
    let isLoading: Bool
    let title: LocalizedStringKey

    var body: some View {
        if !search.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            AppEmptyState(
                icon: "magnifyingglass", title: Text("No matches"),
                actions: {
                    AppButton("Clear search") { search = "" }
                })
        } else if isLoading {
            ProgressView("Loading…").frame(maxWidth: .infinity)
        } else {
            AppEmptyState(icon: "network", title: Text(title))
        }
    }
}

struct ToolkitErrorBanner: View {
    let message: String

    var body: some View {
        AppBanner(
            Text(verbatim: message),
            tone: .danger,
            icon: "exclamationmark.triangle.fill"
        )
        .textSelection(.enabled)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text("Error"))
        .accessibilityValue(message)
    }
}

// MARK: - Status and progress

/// One status zone shared by probe screens: activity indicator, status pill
/// and optional secondary detail. The status sits in the same place whether
/// the screen is idle, running or showing a result.
struct ToolkitStatusLine: View {
    let text: String
    let tone: StatusTone
    var isRunning = false
    /// A fraction from `ToolkitProgress.fraction` when the total is known;
    /// nil keeps the indicator indeterminate while running.
    var progress: Double?
    var detail: String?

    var body: some View {
        HStack(spacing: DesignToken.Spacing.small) {
            if isRunning {
                if let progress {
                    ProgressView(value: ToolkitProgress.clamp(progress))
                        .controlSize(.small)
                        .frame(width: 64)
                        .accessibilityLabel(Text("Progress"))
                } else {
                    ProgressView()
                        .controlSize(.small)
                        .accessibilityLabel(Text("Progress"))
                }
            }
            StatusPill(text: text, tone: tone)
                .fixedSize(horizontal: true, vertical: false)
            if let detail, !detail.isEmpty {
                Text(detail)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

// MARK: - Chips

/// Compact wrapping list of service/role labels used in device inspectors.
struct ToolkitChips: View {
    let items: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.tight) {
            ForEach(items, id: \.self) { item in
                AppBadge(text: item, color: .accentColor, style: .pill, labelColor: .primary)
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
        AppBadge(text: text, color: color, style: .rounded)
    }
}

/// DNS record badges are a category, not a status, so they stay one declared
/// table — but every tone comes from `AppPalette`, like the rest of the app.
/// Ten system hues became four measured roles; the type letter on the badge is
/// what distinguishes a record, not a fifth shade of blue.
enum ToolkitTypeColor {
    static func color(for type: DNSRecordType) -> Color {
        switch type {
        case .a, .aaaa, .srv, .ptr: return AppPalette.info
        case .cname, .ns: return AppPalette.ok
        case .mx, .txt: return AppPalette.warning
        case .soa, .caa: return AppPalette.danger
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
