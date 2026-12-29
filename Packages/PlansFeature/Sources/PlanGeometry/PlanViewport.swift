import Foundation

public struct PlanViewport: Hashable, Sendable {
    public var originX: Double
    public var originY: Double
    public var zoom: Double

    public init(originX: Double = 0, originY: Double = 0, zoom: Double = 1) {
        self.originX = originX
        self.originY = originY
        self.zoom = zoom
    }

    public func viewPoint(for point: PlanPoint) -> PlanPoint {
        PlanPoint(x: originX + point.x * zoom, y: originY + point.y * zoom)
    }

    public func planPoint(for point: PlanPoint) -> PlanPoint {
        PlanPoint(x: (point.x - originX) / zoom, y: (point.y - originY) / zoom)
    }
}
