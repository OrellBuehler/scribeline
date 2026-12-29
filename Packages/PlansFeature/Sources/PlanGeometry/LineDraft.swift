import ScribelineCore

public struct LineDraft: Hashable, Sendable {
    public private(set) var start: PagePoint?
    public private(set) var end: PagePoint?

    public init() {}

    public var line: PlanLine? {
        guard let start, let end else { return nil }
        return PlanLine(start: start, end: end)
    }

    @discardableResult
    public mutating func place(_ point: PagePoint) -> Bool {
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

    public func preview(to point: PagePoint) -> PlanLine? {
        guard let start else { return nil }
        return PlanLine(start: start, end: end ?? point)
    }
}
