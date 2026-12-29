import CoreGraphics

/// Pure geometry for the Analyzer workspace. The table, inspector and bottom
/// panel share one window, so a saved panel size is only a preference: the
/// actual frame is clamped to the space that is really available.
enum WorkspaceLayout {
    static let minTableWidth: CGFloat = 280
    static let minTableHeight: CGFloat = 180
    static let minInspectorWidth: CGFloat = 250
    static let maxInspectorWidth: CGFloat = 500
    static let minBottomPanelHeight: CGFloat = 150
    static let maxBottomPanelHeight: CGFloat = 600
    static let panelChromeHeight: CGFloat = 36
    static let minPanelWorkspaceHeight: CGFloat = 110

    static func inspectorWidth(
        preferred: CGFloat, containerWidth: CGFloat, showInspector: Bool
    ) -> CGFloat {
        guard showInspector else { return 0 }
        let available = max(0, containerWidth - minTableWidth)
        let upper = min(maxInspectorWidth, available)
        let lower = min(minInspectorWidth, upper)
        return max(lower, min(upper, preferred))
    }

    static func bottomPanelHeight(preferred: CGFloat, containerHeight: CGFloat) -> CGFloat {
        let available = max(0, containerHeight - minTableHeight)
        let minimum = max(minBottomPanelHeight, minPanelWorkspaceHeight + panelChromeHeight)
        let upper = min(maxBottomPanelHeight, available)
        let lower = min(minimum, upper)
        return max(lower, min(upper, preferred))
    }
}
