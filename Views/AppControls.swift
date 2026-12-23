import SwiftUI

// MARK: - Buttons

enum AppButtonTone {
    case primary
    case secondary
    case quiet

    var foreground: Color {
        switch self {
        case .primary: return Theme.Surface.onAccent
        case .secondary: return .primary
        case .quiet: return .accentColor
        }
    }

    var background: Color {
        switch self {
        case .primary: return .accentColor
        case .secondary: return Theme.Surface.panel
        case .quiet: return .clear
        }
    }

    var border: Color {
        switch self {
        case .primary: return .clear
        case .secondary: return Color.secondary.opacity(DesignToken.Toolbar.strokeOpacity)
        case .quiet: return .clear
        }
    }
}

/// The app's one button. Toolbars, cards and empty states use it instead of
/// mixing `.bordered`, `.borderedProminent`, `.link` and `.plain`, so a refresh
/// button looks the same in every tool.
struct AppButton: View {
    let title: LocalizedStringKey
    var systemImage: String?
    var tone: AppButtonTone = .secondary
    var isBusy = false
    var help: LocalizedStringKey?
    var isEnabled = true

    let action: () -> Void

    init(
        _ title: LocalizedStringKey,
        systemImage: String? = nil,
        tone: AppButtonTone = .secondary,
        isBusy: Bool = false,
        help: LocalizedStringKey? = nil,
        isEnabled: Bool = true,
        action: @escaping () -> Void
    ) {
        self.title = title
        self.systemImage = systemImage
        self.tone = tone
        self.isBusy = isBusy
        self.help = help
        self.isEnabled = isEnabled
        self.action = action
    }

    /// Variant for a title that is already localized at runtime (a computed
    /// `String`), so the call site does not have to build a `LocalizedStringKey`.
    init(
        localized title: String,
        systemImage: String? = nil,
        tone: AppButtonTone = .secondary,
        isBusy: Bool = false,
        help: LocalizedStringKey? = nil,
        isEnabled: Bool = true,
        action: @escaping () -> Void
    ) {
        self.init(
            LocalizedStringKey(title), systemImage: systemImage, tone: tone, isBusy: isBusy,
            help: help, isEnabled: isEnabled, action: action)
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: DesignToken.Spacing.tight) {
                if isBusy {
                    ProgressView().controlSize(.mini)
                } else if let systemImage {
                    Image(systemName: systemImage)
                        .font(DesignToken.Typography.controlIcon)
                }
                Text(title)
                    .font(.caption)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .foregroundColor(tone.foreground)
            .padding(.horizontal, DesignToken.Spacing.small)
            .frame(height: DesignToken.Toolbar.height)
            .background(
                tone.background, in: RoundedRectangle(cornerRadius: DesignToken.Radius.control)
            )
            .overlay(
                RoundedRectangle(cornerRadius: DesignToken.Radius.control)
                    .strokeBorder(tone.border, lineWidth: DesignToken.Stroke.hairline)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled || isBusy)
        .help(help ?? title)
        .accessibilityLabel(Text(title))
    }
}

/// Icon-only variant of `AppButton` for a header strip.
struct AppIconButton: View {
    let systemImage: String
    let label: LocalizedStringKey
    var tone: AppButtonTone = .secondary
    var tint: Color?
    var isActive = false

    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(DesignToken.Typography.toolbarIcon)
                .foregroundColor(tint ?? (isActive ? .accentColor : .primary))
                .frame(width: DesignToken.Toolbar.iconWidth)
                .frame(height: DesignToken.Toolbar.height)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .appToolbarChrome(isActive: isActive)
        .help(Text(label))
        .accessibilityLabel(Text(label))
        .accessibilityValue(isActive ? String(localized: "On") : "")
    }
}

// MARK: - Lists

/// The app's one list row: optional glyph, title, optional subtitle, optional
/// trailing badge and a selection state. Sidebars, tool palettes and pickers
/// share it so the selection colour, padding and type scale never drift.
struct AppListRow: View {
    var icon: String?
    /// Optional leading status dot, used by monitors and live lists.
    var statusColor: Color?
    let title: String
    var subtitle: String?
    var trailingText: String?
    var isSelected = false
    /// Edit-mode checkbox. `nil` hides it; the row stays a normal row.
    var isMarked: Bool?
    var isEnabled = true
    var help: String?

    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: DesignToken.Spacing.small) {
                if let statusColor {
                    Circle()
                        .fill(statusColor)
                        .frame(width: DesignToken.Layout.statusDot, height: DesignToken.Layout.statusDot)
                } else if let icon {
                    Image(systemName: icon)
                        .font(Theme.Typography.caption)
                        .frame(width: Theme.Layout.rowIconSlot)
                }
                VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                    Text(title)
                        .font(Theme.Typography.bodyText)
                        .lineLimit(2)
                    if let subtitle {
                        Text(subtitle)
                            .font(.caption2)
                            .foregroundColor(
                                isSelected ? Theme.Surface.onAccentMuted : .secondary
                            )
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: DesignToken.Spacing.tight)
                if let isMarked {
                    Image(systemName: isMarked ? "checkmark.circle.fill" : "circle")
                        .font(DesignToken.Typography.tabItem)
                        .foregroundColor(isSelected ? Theme.Surface.onAccent : .secondary)
                        .accessibilityHidden(true)
                }
                if let trailingText {
                    AppBadge(
                        text: trailingText,
                        color: isSelected ? Theme.Surface.onAccent : .secondary,
                        style: .pill,
                        labelColor: isSelected ? Theme.Surface.onAccent : .secondary)
                }
            }
            .padding(.horizontal, DesignToken.Spacing.small)
            .padding(.vertical, DesignToken.Spacing.tight)
            .frame(maxWidth: .infinity, alignment: .leading)
            .foregroundColor(
                isSelected ? Theme.Surface.onAccent : (isEnabled ? .primary : .secondary)
            )
            .background(
                isSelected ? Color.accentColor : Color.clear,
                in: RoundedRectangle(cornerRadius: DesignToken.Radius.control)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .help(help ?? title)
    }
}

/// The one expandable section: the whole header row is the button, the chevron
/// turns, and the body follows the app's motion setting.
///
/// `DisclosureGroup` only opened from its small chevron on macOS, and the three
/// remaining copies each picked their own inset and animation. This keeps the
/// hit area on the full row and the chrome identical everywhere.
struct AppDisclosureGroup<Label: View, Content: View>: View {
    @Binding var isExpanded: Bool
    private let label: Label
    private let content: Content
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(
        isExpanded: Binding<Bool>,
        @ViewBuilder label: () -> Label,
        @ViewBuilder content: () -> Content
    ) {
        _isExpanded = isExpanded
        self.label = label()
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.16)) {
                    isExpanded.toggle()
                }
            } label: {
                HStack(spacing: DesignToken.Spacing.tight) {
                    Image(systemName: "chevron.right")
                        .font(Theme.Typography.chevron)
                        .foregroundColor(.secondary)
                        .rotationEffect(.degrees(isExpanded ? 90 : 0))
                        .frame(width: Theme.Layout.chevronSlot)
                        .accessibilityHidden(true)
                    label
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isButton)

            if isExpanded {
                content
                    .padding(.top, DesignToken.Spacing.tight)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
    }
}

// MARK: - Search

/// One search field for sidebars and tool headers.
struct AppSearchField: View {
    let placeholder: LocalizedStringKey
    @Binding var text: String
    /// The screen's own focus state, so a palette or a toolbar can focus the
    /// field without rebuilding it.
    var focus: FocusState<Bool>.Binding?
    /// A single toolbar row instead of a 44 pt sidebar field.
    var isCompact: Bool
    var onSubmit: (() -> Void)?

    init(
        placeholder: LocalizedStringKey,
        text: Binding<String>,
        focus: FocusState<Bool>.Binding? = nil,
        isCompact: Bool = false,
        onSubmit: (() -> Void)? = nil
    ) {
        self.placeholder = placeholder
        self._text = text
        self.focus = focus
        self.isCompact = isCompact
        self.onSubmit = onSubmit
    }

    var body: some View {
        HStack(spacing: DesignToken.Spacing.tight) {
            Image(systemName: "magnifyingglass")
                .font(.caption)
                .foregroundColor(.secondary)
                .accessibilityHidden(true)
            input
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel("Clear search")
            }
        }
        .padding(.horizontal, isCompact ? DesignToken.Spacing.tight : DesignToken.Spacing.small)
        .frame(height: isCompact ? DesignToken.Layout.compactFieldHeight : DesignToken.Toolbar.height)
        .background(
            DesignToken.Surface.controlFill,
            in: RoundedRectangle(cornerRadius: DesignToken.Radius.control))
    }

    @ViewBuilder
    private var input: some View {
        if let focus {
            field.focused(focus)
        } else {
            field
        }
    }

    private var field: some View {
        TextField(placeholder, text: $text)
            .textFieldStyle(.plain)
            .font(Theme.Typography.bodyText)
            .onSubmit { onSubmit?() }
    }
}

// MARK: - Header strip

/// One header strip for every toolkit screen: tabs or a title on the left,
/// actions on the right, the same padding and the divider underneath. Screens
/// no longer build their own `HStack` + `Divider`, which is why Connections and
/// Network Monitor used to read as two different apps.
struct ToolkitHeaderBar<Content: View, Trailing: View>: View {
    private let title: Text?
    private let subtitle: Text?
    private let content: Content
    private let trailing: Trailing

    init(
        title: LocalizedStringKey? = nil,
        subtitle: Text? = nil,
        @ViewBuilder content: () -> Content,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.title = title.map { Text($0) }
        self.subtitle = subtitle
        self.content = content()
        self.trailing = trailing()
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: DesignToken.Spacing.small) {
                if let title {
                    VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                        title.font(Theme.Typography.cardTitle)
                        if let subtitle {
                            subtitle
                                .font(.caption2)
                                .foregroundColor(.secondary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                }
                content
                Spacer(minLength: 0)
                trailing
            }
            // A minimum row height keeps one-line strips at the toolbar size
            // while a two-line title block (the toolkit detail header) is not
            // clipped by the 28 pt frame.
            .frame(minHeight: DesignToken.Toolbar.height)
            .padding(.horizontal, DesignToken.Layout.contentPadding)
            .padding(.vertical, DesignToken.Spacing.small)
            Divider()
        }
        .background(Theme.Surface.window)
    }
}

extension ToolkitHeaderBar where Trailing == EmptyView {
    init(@ViewBuilder content: () -> Content) {
        self.init(content: content, trailing: { EmptyView() })
    }
}

extension ToolkitHeaderBar where Content == EmptyView {
    init(
        title: LocalizedStringKey,
        subtitle: Text? = nil,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.init(
            title: title, subtitle: subtitle,
            content: { EmptyView() }, trailing: trailing)
    }
}

extension ToolkitHeaderBar where Content == EmptyView, Trailing == EmptyView {
    init(title: LocalizedStringKey, subtitle: Text? = nil) {
        self.init(
            title: title, subtitle: subtitle,
            content: { EmptyView() }, trailing: { EmptyView() })
    }
}
