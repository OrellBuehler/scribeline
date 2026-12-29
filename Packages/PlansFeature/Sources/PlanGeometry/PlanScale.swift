import ScribelineCore

public struct PlanScale: Hashable, Sendable {
    public enum Status: Hashable, Sendable {
        case unconfirmed
        case confirmed
        case mismatch
    }

    public static let tolerance = 0.02

    public var reference: ScaleReference
    public var check: ScaleReference?

    public init?(reference: ScaleReference, check: ScaleReference? = nil) {
        guard reference.metersPerPageUnit != nil else { return nil }
        self.reference = reference
        self.check = check
    }

    public init?(_ plan: Plan) {
        guard let reference = plan.scale else { return nil }
        self.init(reference: reference, check: plan.scaleCheck)
    }

    public var expectedCheckLength: Length? {
        guard let check, let metersPerPageUnit = reference.metersPerPageUnit else { return nil }
        return Length(checking: check.line.length * metersPerPageUnit, in: .meters)
    }

    public var deviation: Double? {
        guard let check, let expected = check.metersPerPageUnit, let actual = reference.metersPerPageUnit
        else { return nil }
        return abs(actual - expected) / expected
    }

    public var status: Status {
        guard check != nil else { return .unconfirmed }
        guard let deviation else { return .mismatch }
        return deviation <= Self.tolerance ? .confirmed : .mismatch
    }

    public var metersPerPageUnit: Double? {
        guard let check, status == .confirmed else { return nil }
        return (reference.length.meters + check.length.meters) / (reference.line.length + check.line.length)
    }

    public func length(of line: PlanLine) -> Length? {
        metersPerPageUnit.flatMap { Length(checking: $0 * line.length, in: .meters) }
    }

    public func isSeparateDistance(_ line: PlanLine) -> Bool {
        let first = reference.line
        let sameWay = max(first.start.distance(to: line.start), first.end.distance(to: line.end))
        let reversed = max(first.start.distance(to: line.end), first.end.distance(to: line.start))
        return min(sameWay, reversed) > first.length * 0.05
    }
}

extension ScaleReference {
    public var line: PlanLine {
        PlanLine(start: from, end: to)
    }

    public init(line: PlanLine, length: Length) {
        self.init(from: line.start, to: line.end, length: length)
    }
}
