public struct LineDraft: Hashable, Sendable {
    public private(set) var start: PlanPoint?
    public private(set) var end: PlanPoint?

    public init() {}

    public var line: PlanLine? {
        guard let start, let end else { return nil }
        return PlanLine(start: start, end: end)
    }

    @discardableResult
    public mutating func place(_ point: PlanPoint) -> Bool {
        guard let start else {
            start = point
            return true
        }
        guard end == nil, start.distance(to: point) > 0 else { return false }
        end = point
        return true
    }

    public mutating func undo() {
        if end != nil {
            end = nil
        } else {
            start = nil
        }
    }

    public func preview(to point: PlanPoint) -> PlanLine? {
        guard let start else { return nil }
        return PlanLine(start: start, end: end ?? point)
    }
}
