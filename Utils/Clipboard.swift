import AppKit

/// The one place that writes to the general pasteboard.
///
/// Copy actions used to pair `clearContents()` with `setString` by hand in
/// forty places, and a reader had to check each of them to know whether the
/// old contents were replaced or appended to. Every copy now goes through here,
/// so the clearing and the new contents always travel together.
enum Clipboard {
    static func copy(_ text: String) {
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
    }

    /// Report-style copy: one line per element, no trailing newline.
    static func copy(lines: [String]) {
        copy(lines.joined(separator: "\n"))
    }
}
