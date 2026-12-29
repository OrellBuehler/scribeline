import Foundation
import ScribelineCore

public struct PlanViewport: Hashable, Sendable {
    public var origin: CGPoint
    public var zoom: Double

    public init(origin: CGPoint = .zero, zoom: Double = 1) {
        self.origin = origin
        self.zoom = zoom
    }

    public func viewPoint(for point: PagePoint) -> CGPoint {
        CGPoint(x: origin.x + point.x * zoom, y: origin.y + point.y * zoom)
    }

    public func pagePoint(for point: CGPoint) -> PagePoint {
        PagePoint(x: (point.x - origin.x) / zoom, y: (point.y - origin.y) / zoom)
    }
}
