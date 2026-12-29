import ScribelineCore
import ScribelineUI

extension ProjectKind {
  var title: String {
    switch self {
    case .floor: localized("Floor")
    case .door: localized("Interior door")
    case .wardrobe: localized("Built-in wardrobe")
    case .other: localized("Something else")
    }
  }

  var symbol: String {
    switch self {
    case .floor: "square.grid.3x3"
    case .door: "door.left.hand.closed"
    case .wardrobe: "cabinet"
    case .other: "hammer"
    }
  }
}

extension ProjectStatus {
  var title: String {
    switch self {
    case .active: localized("In progress")
    case .planned: localized("Planned")
    case .done: localized("Finished")
    }
  }
}

extension Checklist {
  var progressText: String {
    if steps.isEmpty {
      localized("No steps yet")
    } else if completedCount == 0 {
      localized("Not started")
    } else {
      localized("\(completedCount) of \(steps.count) steps done")
    }
  }

  func state(of step: Step) -> StepState {
    if step.isDone {
      .done
    } else if step.id == current?.id {
      .current
    } else if missing(for: step.id).isEmpty {
      .upcoming
    } else {
      .blocked
    }
  }
}
