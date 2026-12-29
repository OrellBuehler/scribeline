import ScribelineCore

public struct ScaleSetup: Hashable, Sendable {
    public enum Step: Hashable, Sendable {
        case referenceLine
        case referenceLength
        case checkLine
        case checkLength
        case confirmed
        case mismatch
    }

    public private(set) var draft = LineDraft()
    public private(set) var scale: PlanScale?

    public init() {}

    public var step: Step {
        guard let scale else {
            return draft.line == nil ? .referenceLine : .referenceLength
        }
        switch scale.status {
        case .confirmed: return .confirmed
        case .mismatch: return .mismatch
        case .unconfirmed: return draft.line == nil ? .checkLine : .checkLength
        }
    }

    public var canPlacePoint: Bool {
        step == .referenceLine || step == .checkLine
    }

    @discardableResult
    public mutating func place(_ point: PagePoint) -> Bool {
        guard canPlacePoint else { return false }
        if let scale, let start = draft.start,
           !scale.isSeparateDistance(PlanLine(start: start, end: point)) {
            return false
        }
        return draft.place(point)
    }

    @discardableResult
    public mutating func enter(_ length: Length) -> Bool {
        guard let line = draft.line, length > .zero else { return false }
        let distance = ScaleReference(line: line, length: length)
        if scale == nil {
            scale = PlanScale(reference: distance)
        } else {
            scale?.check = distance
        }
        draft = LineDraft()
        return true
    }

    public mutating func undo() {
        draft.undo()
    }

    public mutating func repeatCheck() {
        scale?.check = nil
        draft = LineDraft()
    }

    public mutating func startOver() {
        self = ScaleSetup()
    }
}
