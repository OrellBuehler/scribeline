import ScribelineStore

package struct ScaleSetup: Hashable, Sendable {
  package enum Step: Hashable, Sendable {
    case referenceLine
    case referenceLength
    case checkLine
    case checkLength
    case confirmed
    case mismatch
  }

  package private(set) var draft = LineDraft()
  package private(set) var scale: PlanScale?

  package init() {}

  package var step: Step {
    guard let scale else {
      return draft.line == nil ? .referenceLine : .referenceLength
    }
    switch scale.status {
    case .confirmed: return .confirmed
    case .mismatch: return .mismatch
    case .unconfirmed: return draft.line == nil ? .checkLine : .checkLength
    }
  }

  package var canPlacePoint: Bool {
    step == .referenceLine || step == .checkLine
  }

  @discardableResult
  package mutating func place(_ point: PagePoint) -> Bool {
    guard canPlacePoint else { return false }
    if let scale, let start = draft.start,
      !scale.isSeparateDistance(PlanLine(start: start, end: point))
    {
      return false
    }
    return draft.place(point)
  }

  @discardableResult
  package mutating func enter(_ length: Length) -> Bool {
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

  package mutating func undo() {
    draft.undo()
  }

  package mutating func repeatCheck() {
    scale?.check = nil
    draft = LineDraft()
  }

  package mutating func startOver() {
    self = ScaleSetup()
  }
}
