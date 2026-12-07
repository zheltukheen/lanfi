import Foundation

/// The checked-in What's New excerpt, parsed into blocks the sheet can draw.
///
/// The excerpt is a small markdown file (`Resources/whats-new.md`) written by
/// hand for each release from `CHANGELOG.md`; it is not the full changelog and
/// nothing is fetched. Parsing is deliberately tiny — headings, bullets and
/// paragraphs — because that is all the excerpt uses, and a full markdown
/// engine is a dependency this sheet does not need.
enum ReleaseNotes {
    /// `UserDefaults` key holding the `CFBundleVersion` whose notes were shown.
    static let seenBuildKey = "LanFi.whatsNew.build"
    /// Bundled excerpt name, without the extension.
    static let resourceName = "whats-new"

    struct Block: Identifiable, Equatable {
        enum Kind: Equatable {
            /// `level` is the number of leading `#` characters, 1…6.
            case heading(level: Int)
            case bullet
            case paragraph
        }

        let id: Int
        let kind: Kind
        let text: String
    }

    /// Splits the excerpt into drawable blocks. Blank lines end a paragraph;
    /// consecutive plain lines join into one paragraph, so the markdown can be
    /// wrapped at any width without changing the rendered text.
    static func blocks(from markdown: String) -> [Block] {
        var blocks: [Block] = []
        var paragraph: [String] = []

        func appendParagraphIfNeeded() {
            guard !paragraph.isEmpty else { return }
            blocks.append(
                Block(id: blocks.count, kind: .paragraph, text: paragraph.joined(separator: " ")))
            paragraph.removeAll()
        }

        for rawLine in markdown.components(separatedBy: .newlines) {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty {
                appendParagraphIfNeeded()
                continue
            }
            // HTML comments are notes to whoever edits the excerpt.
            if line.hasPrefix("<!--") { continue }
            if let heading = heading(line) {
                appendParagraphIfNeeded()
                blocks.append(Block(id: blocks.count, kind: .heading(level: heading.level), text: heading.text))
                continue
            }
            if let bullet = bullet(line) {
                appendParagraphIfNeeded()
                blocks.append(Block(id: blocks.count, kind: .bullet, text: bullet))
                continue
            }
            paragraph.append(line)
        }
        appendParagraphIfNeeded()
        return blocks
    }

    /// Shown once per build: a new `CFBundleVersion` is a new set of notes, and
    /// the same build never asks twice.
    static func shouldPresent(currentBuild: String?, seenBuild: String?) -> Bool {
        guard let currentBuild, !currentBuild.isEmpty else { return false }
        return currentBuild != seenBuild
    }

    /// The excerpt shipped in the app bundle, or an empty list when the build
    /// forgot to copy it (the sheet then simply does not open).
    static func bundledBlocks(bundle: Bundle = .main) -> [Block] {
        guard
            let url = bundle.url(forResource: resourceName, withExtension: "md"),
            let text = try? String(contentsOf: url, encoding: .utf8)
        else { return [] }
        return blocks(from: text)
    }

    static var currentBuild: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
    }

    private static func heading(_ line: String) -> (level: Int, text: String)? {
        let hashes = line.prefix { $0 == "#" }
        guard !hashes.isEmpty, hashes.count <= 6 else { return nil }
        let rest = line.dropFirst(hashes.count)
        guard rest.hasPrefix(" ") else { return nil }
        let text = rest.trimmingCharacters(in: .whitespaces)
        guard !text.isEmpty else { return nil }
        return (hashes.count, text)
    }

    private static func bullet(_ line: String) -> String? {
        for marker in ["- ", "* "] where line.hasPrefix(marker) {
            let text = String(line.dropFirst(marker.count)).trimmingCharacters(in: .whitespaces)
            return text.isEmpty ? nil : text
        }
        return nil
    }
}
