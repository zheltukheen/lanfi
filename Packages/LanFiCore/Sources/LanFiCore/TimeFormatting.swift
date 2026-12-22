import Foundation

/// Shared ISO-8601 formatting.
///
/// Exporters, CSV writers and table cells used to build a fresh
/// `ISO8601DateFormatter` for every field they wrote — one per network, per
/// sample, per pin — and allocating a formatter costs more than formatting the
/// date. One instance serves everybody; the lock keeps concurrent exports
/// honest, because Foundation does not promise a formatter is safe to format
/// with from several threads at once.
public enum ISOTime {
    nonisolated(unsafe) private static let formatter = ISO8601DateFormatter()
    private static let lock = NSLock()

    public static func string(from date: Date) -> String {
        lock.lock()
        defer { lock.unlock() }
        return formatter.string(from: date)
    }
}

/// The `DateFormatter` recipes the UI keeps asking for. Rows, charts and
/// inspectors formatted dates inside their bodies, so a scrolling table built
/// one formatter per visible cell; these are created once and only read after
/// that.
public enum TimeFormat {
    /// `HH:mm:ss`, for samples that live inside one session.
    public static let clock: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    /// Time only, in the user's locale.
    public static let time: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    /// Date and time in the user's locale, minutes only.
    public static let shortDateTime: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter
    }()

    /// Date and time in the user's locale, seconds included.
    public static let dateTime: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .medium
        return formatter
    }()

    /// `yyyy-MM-dd`, for file names.
    public static let day: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    /// Date and time in a printed report: "15 Jan 2027 at 08:00".
    public static let reportDateTime: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    /// A span in seconds, as "42 s", "12 min" or "1 h 5 min". The monitor, the
    /// reliability card and both report formats each had their own copy, so the
    /// same window could print two ways.
    public static func duration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds.rounded()))
        if total >= 3_600 { return "\(total / 3_600) h \(total % 3_600 / 60) min" }
        if total >= 60 { return "\(total / 60) min" }
        return "\(total) s"
    }
}
