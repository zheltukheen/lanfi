import Foundation

/// Shared ISO-8601 formatting.
///
/// Exporters, CSV writers and table cells used to build a fresh
/// `ISO8601DateFormatter` for every field they wrote — one per network, per
/// sample, per pin — and allocating a formatter costs more than formatting the
/// date. One instance serves everybody; the lock keeps concurrent exports
/// honest, because Foundation does not promise a formatter is safe to format
/// with from several threads at once.
enum ISOTime {
    private static let formatter = ISO8601DateFormatter()
    private static let lock = NSLock()

    static func string(from date: Date) -> String {
        lock.lock()
        defer { lock.unlock() }
        return formatter.string(from: date)
    }
}

/// The `DateFormatter` recipes the UI keeps asking for. Rows, charts and
/// inspectors formatted dates inside their bodies, so a scrolling table built
/// one formatter per visible cell; these are created once and only read after
/// that.
enum TimeFormat {
    /// `HH:mm:ss`, for samples that live inside one session.
    static let clock: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    /// Time only, in the user's locale.
    static let time: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .none
        formatter.timeStyle = .short
        return formatter
    }()

    /// Date and time in the user's locale, minutes only.
    static let shortDateTime: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter
    }()

    /// Date and time in the user's locale, seconds included.
    static let dateTime: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateStyle = .short
        formatter.timeStyle = .medium
        return formatter
    }()

    /// `yyyy-MM-dd`, for file names.
    static let day: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()
}
