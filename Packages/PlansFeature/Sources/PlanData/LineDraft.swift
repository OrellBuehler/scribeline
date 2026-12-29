import ScribelineStore

package struct LineDraft: Hashable, Sendable {
  package private(set) var start: PagePoint?
  package private(set) var end: PagePoint?

  package init() {}

  package var line: PlanLine? {
    guard let start, let end else { return nil }
    return PlanLine(start: start, end: end)
  }

  @discardableResult
  package mutating func place(_ point: PagePoint) -> Bool {
    guard let start else {
      start = point
      return true
    }
    guard end == nil, start.distance(to: point) > 0 else { return false }
    end = point
    return true
  }

  package mutating func undo() {
    if end != nil {
      end = nil
    } else {
      start = nil
    }
  }

  package func preview(to point: PagePoint) -> PlanLine? {
    guard let start else { return nil }
    return PlanLine(start: start, end: end ?? point)
  }
}
