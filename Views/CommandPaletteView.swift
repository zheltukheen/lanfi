import AppKit
import SwiftUI

/// ⌘K palette over every tool, settings page and Wi-Fi workspace panel.
///
/// The entries come from `CommandIndex`, so a new screen is discoverable as
/// soon as it registers a destination; this view only renders and dispatches.
/// Arrow keys move a highlighted row, Return opens it, Escape closes; clicking
/// a row still opens it directly.
struct CommandPaletteView: View {
    let perform: (CommandItem) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var selection = CommandPaletteSelection()
    @State private var keyMonitor: Any?
    @FocusState private var isSearchFocused: Bool

    private var results: [CommandItem] {
        CommandIndex.results(for: query)
    }

    var body: some View {
        VStack(spacing: 0) {
            searchField
            Divider()
            content
        }
        .frame(width: Theme.Layout.paletteWidth, height: Theme.Layout.paletteHeight)
        .background(Theme.Surface.window)
        .onAppear {
            isSearchFocused = true
            selection.reset(to: results)
            installKeyMonitor()
        }
        .onDisappear(perform: removeKeyMonitor)
        .onChange(of: query) { _ in
            // The result set changed under the cursor; keep the row if it is
            // still there, otherwise highlight the new best match.
            selection.reset(to: results)
        }
        .onExitCommand { dismiss() }
    }

    private var searchField: some View {
        HStack(spacing: DesignToken.Spacing.small) {
            AppSearchField(
                placeholder: "Search tools, settings and screens",
                text: $query,
                focus: $isSearchFocused
            )
            Text(verbatim: "↑↓ · return · esc")
                .font(.caption2.monospaced())
                .foregroundColor(.secondary)
        }
        .padding(.horizontal, DesignToken.Spacing.medium)
        .padding(.vertical, DesignToken.Spacing.compact)
    }

    @ViewBuilder
    private var content: some View {
        if query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            placeholder
        } else if results.isEmpty {
            VStack(spacing: DesignToken.Spacing.small) {
                Image(systemName: "questionmark.circle")
                    .font(Theme.Typography.emptyStateIconSmall)
                    .foregroundColor(DesignToken.Surface.emptyStateGlyph)
                Text("No matches")
                    .font(Theme.Typography.cardTitle)
                Text("Try a tool name, a setting or a Wi-Fi panel.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(results) { item in
                            row(item).id(item.id)
                        }
                    }
                    .padding(.bottom, DesignToken.Spacing.small)
                }
                .onChange(of: selection.id) { id in
                    guard let id else { return }
                    withAnimation(.easeOut(duration: 0.1)) {
                        proxy.scrollTo(id, anchor: .center)
                    }
                }
            }
        }
    }

    private var placeholder: some View {
        VStack(spacing: DesignToken.Spacing.small) {
            Image(systemName: "command")
                .font(Theme.Typography.emptyStateIconSmall)
                .foregroundColor(DesignToken.Surface.emptyStateGlyph)
            Text("Type a tool, setting or panel name")
                .font(Theme.Typography.cardTitle)
            Text("↑↓ moves the highlight, Return opens it, Esc closes the palette.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func row(_ item: CommandItem) -> some View {
        let isSelected = selection.id == item.id
        return Button {
            open(item)
        } label: {
            HStack(spacing: DesignToken.Spacing.small) {
                Image(systemName: icon(for: item))
                    .frame(width: DesignToken.Layout.rowIconSlot)
                    .foregroundColor(.accentColor)
                VStack(alignment: .leading, spacing: DesignToken.Spacing.hairline) {
                    Text(item.title)
                        .font(DesignToken.Typography.tabItem)
                    if !item.subtitle.isEmpty {
                        Text(item.subtitle)
                            .font(.caption2)
                            .foregroundColor(.secondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: DesignToken.Spacing.small)
                if item.category != item.subtitle {
                    Text(item.category)
                        .font(.caption)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                if isSelected {
                    Text("↩")
                        .font(.caption2.monospaced())
                        .foregroundColor(.secondary)
                }
            }
            .padding(.horizontal, DesignToken.Spacing.medium)
            .padding(.vertical, DesignToken.Spacing.tight)
            .background(
                RoundedRectangle(cornerRadius: Theme.Radius.control, style: .continuous)
                    .fill(isSelected ? Theme.Surface.selectionFill : Color.clear)
                    .padding(.horizontal, DesignToken.Spacing.tight)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(item.subtitle.isEmpty ? item.title : item.subtitle)
        .accessibilityLabel(item.title)
        .accessibilityHint(item.subtitle)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
        .onHover { hovering in
            // Hovering previews the keyboard target, so the mouse and the
            // keyboard never disagree about what Return will open.
            if hovering { selection = CommandPaletteSelection(id: item.id) }
        }
    }

    private func icon(for item: CommandItem) -> String {
        switch item.destination {
        case .tool(let tool): return tool.icon
        case .settings(let section): return section.icon
        case .wifiTab(let id): return WiFiPanel(rawValue: id)?.icon ?? "wifi"
        }
    }

    // MARK: - Keyboard

    /// A local monitor is used because the search field owns the arrow keys:
    /// SwiftUI would otherwise move the caret instead of the highlight.
    private func installKeyMonitor() {
        guard keyMonitor == nil else { return }
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard isSearchFocused,
                event.modifierFlags.intersection([.command, .option, .control]).isEmpty
            else { return event }
            switch event.keyCode {
            case 126:  // ↑
                move(-1)
                return nil
            case 125:  // ↓
                move(1)
                return nil
            case 36, 76:  // Return, keypad Enter
                openSelected()
                return nil
            case 53:  // Esc
                dismiss()
                return nil
            default:
                return event
            }
        }
    }

    private func removeKeyMonitor() {
        if let keyMonitor {
            NSEvent.removeMonitor(keyMonitor)
            self.keyMonitor = nil
        }
    }

    private func move(_ step: Int) {
        selection.move(by: step, in: results)
    }

    private func openSelected() {
        open(selection.item(in: results) ?? results.first)
    }

    private func open(_ item: CommandItem?) {
        guard let item else { return }
        removeKeyMonitor()
        perform(item)
        dismiss()
    }
}
