import Foundation

public struct PlanPoint: Hashable, Codable, Sendable {
    public var x: Double
    public var y: Double

    public init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    public func distance(to other: PlanPoint) -> Double {
        hypot(other.x - x, other.y - y)
    }
}

public struct PlanLine: Hashable, Codable, Sendable {
    public var start: PlanPoint
    public var end: PlanPoint

    public init(start: PlanPoint, end: PlanPoint) {
        self.start = start
        self.end = end
    }

    public var length: Double {
        start.distance(to: end)
    }

    public var midpoint: PlanPoint {
        PlanPoint(x: (start.x + end.x) / 2, y: (start.y + end.y) / 2)
    }
}

public struct PlanSize: Hashable, Codable, Sendable {
    public var width: Double
    public var height: Double

    public init(width: Double, height: Double) {
        self.width = width
        self.height = height
    }

    public var diagonal: Double {
        hypot(width, height)
    }

    public func clamp(_ point: PlanPoint) -> PlanPoint {
        PlanPoint(x: min(max(point.x, 0), width), y: min(max(point.y, 0), height))
    }
}
