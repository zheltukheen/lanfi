import XCTest

/// Preserves the shared target and its recent list around a test that triggers
/// `AnalysisTarget.shared.remember`, so tests never leak into user defaults.
@MainActor
enum AnalysisTargetTestSupport {
    static func withPreserved<T>(_ body: () async throws -> T) async throws -> T {
        let target = AnalysisTarget.shared
        let previousValue = target.value
        let previousHistory = target.history
        target.clearHistory()
        defer {
            target.clearHistory()
            for item in previousHistory.reversed() {
                target.remember(item)
            }
            target.value = previousValue
        }
        return try await body()
    }
}
