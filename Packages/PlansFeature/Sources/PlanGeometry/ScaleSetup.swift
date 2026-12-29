public struct ScaleSetup: Hashable, Sendable {
    public enum Step: Hashable, Sendable {
        case referenceLine
        case referenceLength
        case checkLine
        case checkLength
        case confirmed
        case mismatch
    }

    public enum LengthProblem: Error, Hashable, Sendable {
        case notPositive
    }

    public private(set) var draft = LineDraft()
    public private(set) var scale: PlanScale?

    public init() {}

    public init(continuing scale: PlanScale) {
        self.scale = PlanScale(reference: scale.reference)
    }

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
    public mutating func place(_ point: PlanPoint) -> Bool {
        guard canPlacePoint else { return false }
        if let scale, let start = draft.start,
           !scale.isSeparateDistance(PlanLine(start: start, end: point)) {
            return false
        }
        return draft.place(point)
    }

    public mutating func enterLength(millimetres: Double) throws(LengthProblem) {
        guard let line = draft.line else { return }
        guard let distance = ReferenceDistance(line: line, millimetres: millimetres) else {
            throw .notPositive
        }
        if scale == nil {
            scale = PlanScale(reference: distance)
        } else {
            scale?.check = distance
        }
        draft = LineDraft()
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
