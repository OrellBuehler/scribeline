import ScribelineCore
import ScribelineUI

extension ProjectKind {
  var title: String {
    switch self {
    case .floor: "Floor"
    case .door: "Interior door"
    case .wardrobe: "Built-in wardrobe"
    case .other: "Something else"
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
    case .active: "In progress"
    case .planned: "Planned"
    case .done: "Finished"
    }
  }
}

extension Checklist {
  var progressText: String {
    if steps.isEmpty {
      "No steps yet"
    } else if completedCount == 0 {
      "Not started"
    } else {
      "\(completedCount) of \(steps.count) steps done"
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
