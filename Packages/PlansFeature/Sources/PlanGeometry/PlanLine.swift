import ScribelineCore

public struct PlanLine: Hashable, Sendable {
    public var start: PagePoint
    public var end: PagePoint

    public init(start: PagePoint, end: PagePoint) {
        self.start = start
        self.end = end
    }

    public var length: Double {
        start.distance(to: end)
    }

    public var midpoint: PagePoint {
        PagePoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
    }
}

public struct PlanSize: Hashable, Sendable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }

    public var center: PagePoint {
        PagePoint(x: width / 2, y: height / 2)
    }

    public func clamp(_ point: PagePoint) -> PagePoint {
        PagePoint(x: min(max(point.x, 0), width), y: min(max(point.y, 0), height))
    }
}
