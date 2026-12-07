import SwiftUI

/// The once-per-build release notes sheet.
///
/// It reads the checked-in `Resources/whats-new.md` excerpt and opens by itself
/// the first time a build runs; the caller stores the build number that was
/// shown. There is no network access and no full markdown engine — the excerpt
/// only uses headings, bullets and paragraphs.
struct WhatsNewView: View {
    let blocks: [ReleaseNotes.Block]
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: DesignToken.Spacing.large) {
            AppSheetHeader(
                icon: "sparkles",
                title: "What's New",
                subtitle: "What's new in this build"
            ) {
                Button("Done", action: onDismiss)
                    .keyboardShortcut(.defaultAction)
            }

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: DesignToken.Spacing.medium) {
                    ForEach(blocks) { block in
                        blockView(block)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .appSheet(width: DesignToken.Layout.sheetWidth, minHeight: DesignToken.Layout.sheetMinHeight)
    }

    @ViewBuilder
    private func blockView(_ block: ReleaseNotes.Block) -> some View {
        switch block.kind {
        case .heading(let level):
            Text(inline(block.text))
                .font(level <= 1 ? Theme.Typography.heading : Font.headline)
                .padding(.top, DesignToken.Spacing.small)
        case .bullet:
            HStack(alignment: .firstTextBaseline, spacing: DesignToken.Spacing.small) {
                Text(verbatim: "•")
                    .foregroundColor(.secondary)
                    .accessibilityHidden(true)
                Text(inline(block.text))
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
            }
        case .paragraph:
            Text(inline(block.text))
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Inline markdown (`**bold**`, `` `code` ``, links) inside one block.
    private func inline(_ text: String) -> AttributedString {
        (try? AttributedString(
            markdown: text,
            options: AttributedString.MarkdownParsingOptions(
                interpretedSyntax: .inlineOnlyPreservingWhitespace)))
            ?? AttributedString(text)
    }
}
