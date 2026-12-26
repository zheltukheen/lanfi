import Foundation

/// Progress rules shared by probe screens. A long action shows a determinate
/// bar when the total is known and an indeterminate spinner otherwise; both
/// stay in the same status zone.
enum ToolkitProgress {
    /// A determinate fraction for a running job, or nil when the job has no
    /// known total and the indicator must stay indeterminate.
    static func fraction(completed: Int, total: Int) -> Double? {
        guard total > 0 else { return nil }
        return clamp(Double(completed) / Double(total))
    }

    /// Keeps a progress value inside 0...1 even if the source overshoots.
    static func clamp(_ value: Double) -> Double {
        guard value.isFinite else { return 0 }
        return min(max(value, 0), 1)
    }
}
