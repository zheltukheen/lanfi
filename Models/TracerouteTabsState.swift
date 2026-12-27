import Foundation
import LanFiCore

/// The two tabs of the merged Traceroute screen. `trace` is the single pass
/// with a map and hop table; `continuous` is MTR, the same route repeated over
/// time. The old `traceroute` route opens the first tab, `mtr` opens the second.
enum TracerouteTabRoute: String, CaseIterable, Identifiable, Equatable, Sendable {
    case trace
    case continuous

    var id: String { rawValue }

    static func tab(for tool: ToolboxTool) -> TracerouteTabRoute {
        tool == .mtr ? .continuous : .trace
    }

    var tool: ToolboxTool {
        self == .continuous ? .mtr : .visualTraceroute
    }
}

enum TracerouteTabsState {
    /// Keep one target across the tabs until the other tab has its own result.
    /// A finished or running result keeps the host it measured.
    static func hostForMTR(
        visualHost: String, mtrHost: String, mtrHasResult: Bool, mtrIsRunning: Bool
    ) -> String {
        guard !mtrHasResult, !mtrIsRunning, !visualHost.isEmpty else { return mtrHost }
        return visualHost
    }

    static func hostForTrace(
        visualHost: String, mtrHost: String, visualHasResult: Bool, visualIsRunning: Bool
    ) -> String {
        guard !visualHasResult, !visualIsRunning, !mtrHost.isEmpty else { return visualHost }
        return mtrHost
    }

    static func canCopy(
        for tab: TracerouteTabRoute, visualHasResult: Bool, mtrHasReport: Bool
    ) -> Bool {
        switch tab {
        case .trace: return visualHasResult
        case .continuous: return mtrHasReport
        }
    }

    /// Copy always reads the tab that is on screen, never the hidden one.
    static func copyText(
        for tab: TracerouteTabRoute, visual: String, mtr: String?
    ) -> String? {
        switch tab {
        case .trace:
            return visual.isEmpty ? nil : visual
        case .continuous:
            guard let mtr, !mtr.isEmpty else { return nil }
            return mtr
        }
    }
}
