import CoreGraphics
import Foundation

/// Zoom and pan of the survey plan. Only geometry goes through this value:
/// the renderer keeps strokes, dots and labels at a fixed screen size, so
/// zooming out no longer shrinks the tools drawn on the map.
public struct SurveyPlanViewport: Equatable, Sendable {
    public static let zoomRange: ClosedRange<CGFloat> = 0.6...6

    public let sheet: CGRect
    public var zoom: CGFloat
    public var pan: CGSize

    public init(sheet: CGRect, zoom: CGFloat = 1, pan: CGSize = .zero) {
        self.sheet = sheet
        self.zoom = zoom
        self.pan = pan
    }

    /// The sheet as drawn: scaled around its centre, then panned.
    public var zoomedSheet: CGRect {
        let scale = max(zoom, 0.01)
        let width = sheet.width * scale
        let height = sheet.height * scale
        return CGRect(
            x: sheet.midX - width / 2 + pan.width,
            y: sheet.midY - height / 2 + pan.height,
            width: width,
            height: height)
    }

    /// A screen point as plan fractions (0...1), or nil outside the plan.
    public func normalized(_ point: CGPoint) -> CGPoint? {
        let rect = zoomedSheet
        guard rect.width > 0, rect.height > 0 else { return nil }
        let x = (point.x - rect.minX) / rect.width
        let y = (point.y - rect.minY) / rect.height
        guard (0...1).contains(x), (0...1).contains(y) else { return nil }
        return CGPoint(x: x, y: y)
    }

    /// Keeps the drawn sheet reachable: at 1× it already fits, above that the
    /// pan stops at the plan's own edges.
    public func clampedPan(_ candidate: CGSize, in size: CGSize) -> CGSize {
        let limitX = max(0, (sheet.width * zoom - size.width) / 2)
        let limitY = max(0, (sheet.height * zoom - size.height) / 2)
        return CGSize(
            width: min(max(candidate.width, -limitX), limitX),
            height: min(max(candidate.height, -limitY), limitY))
    }

    public func zoomed(by factor: CGFloat) -> SurveyPlanViewport {
        var copy = self
        copy.zoom = min(max(zoom * factor, Self.zoomRange.lowerBound), Self.zoomRange.upperBound)
        if copy.zoom <= 1 { copy.pan = .zero }
        return copy
    }
}
