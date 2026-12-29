import ScribelineStore

package struct PlanScale: Hashable, Sendable {
  package enum Status: Hashable, Sendable {
    case unconfirmed
    case confirmed
    case mismatch
  }

  package static let tolerance = 0.02

  package var reference: ScaleReference
  package var check: ScaleReference?

  package init?(reference: ScaleReference, check: ScaleReference? = nil) {
    guard reference.metersPerPageUnit != nil else { return nil }
    self.reference = reference
    self.check = check
  }

  package init?(_ plan: Plan) {
    guard let reference = plan.scale else { return nil }
    self.init(reference: reference, check: plan.scaleCheck)
  }

  package var expectedCheckLength: Length? {
    guard let check, let metersPerPageUnit = reference.metersPerPageUnit else { return nil }
    return Length(checking: check.line.length * metersPerPageUnit, in: .meters)
  }

  package var deviation: Double? {
    guard let check, let expected = check.metersPerPageUnit, let actual = reference.metersPerPageUnit
    else { return nil }
    return abs(actual - expected) / expected
  }

  package var status: Status {
    guard check != nil else { return .unconfirmed }
    guard let deviation else { return .mismatch }
    return deviation <= Self.tolerance ? .confirmed : .mismatch
  }

  package var metersPerPageUnit: Double? {
    guard let check, status == .confirmed else { return nil }
    return (reference.length.meters + check.length.meters) / (reference.line.length + check.line.length)
  }

  package func length(of line: PlanLine) -> Length? {
    metersPerPageUnit.flatMap { Length(checking: $0 * line.length, in: .meters) }
  }

  package func isSeparateDistance(_ line: PlanLine) -> Bool {
    let first = reference.line
    let sameWay = max(first.start.distance(to: line.start), first.end.distance(to: line.end))
    let reversed = max(first.start.distance(to: line.end), first.end.distance(to: line.start))
    return min(sameWay, reversed) > first.length * 0.05
  }
}

extension ScaleReference {
  package var line: PlanLine {
    PlanLine(start: from, end: to)
  }

  package init(line: PlanLine, length: Length) {
    self.init(from: line.start, to: line.end, length: length)
  }
}
