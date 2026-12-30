import ScribelineCore

struct Checklist: Equatable, Sendable {
  let steps: [Step]
  private let requirements: [Step.ID: [Step.ID]]

  init(steps: [Step] = [], dependencies: [StepDependency] = []) {
    self.steps = steps
    self.requirements = Dictionary(grouping: dependencies, by: \.stepID)
      .mapValues { $0.map(\.requiredStepID) }
  }

  var completedCount: Int { steps.count(where: \.isDone) }

  var isComplete: Bool { !steps.isEmpty && completedCount == steps.count }

  func status(of project: Project) -> ProjectStatus {
    if isComplete { return .done }
    return completedCount > 0 || project.status != .planned ? .active : .planned
  }

  var current: Step? {
    let open = steps.filter { !$0.isDone }
    let openIDs = Set(open.map(\.id))
    return open.first { !(requirements[$0.id] ?? []).contains(where: openIDs.contains) } ?? open.first
  }

  func required(for id: Step.ID) -> [Step] {
    let ids = Set(requirements[id] ?? [])
    return steps.filter { ids.contains($0.id) }
  }

  func missing(for id: Step.ID) -> [Step] {
    required(for: id).filter { !$0.isDone }
  }

  func number(of id: Step.ID) -> Int? {
    steps.firstIndex { $0.id == id }.map { $0 + 1 }
  }

  func canRequire(_ candidate: Step.ID, for id: Step.ID) -> Bool {
    var seen: Set<Step.ID> = []
    var open = [candidate]
    while let next = open.popLast() {
      if next == id { return false }
      if seen.insert(next).inserted {
        open += requirements[next] ?? []
      }
    }
    return true
  }
}
