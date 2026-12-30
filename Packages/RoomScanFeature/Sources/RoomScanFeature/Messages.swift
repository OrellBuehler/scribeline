import RoomPlanning
import ScribelineStore
import SwiftUI

func text(_ key: String.LocalizationValue) -> String {
  String(localized: key, bundle: .module)
}

struct Message: Hashable {
  let title: String
  let details: String
}

extension RoomEditError {
  func message(in draft: RoomDraft) -> Message {
    switch self {
    case .conflict(.wallsCross):
      Message(
        title: text("The walls would cross"),
        details: text("Check this length, then the lengths next to it.")
      )
    case .conflict:
      Message(
        title: text("The lengths do not fit together"),
        details: text("With these lengths the room does not close. Measure this wall and its neighbours again.")
      )
    case .openingDoesNotFit(let id):
      Message(
        title: text("Something does not fit"),
        details: text("\(PlanLabels.opening(id, in: draft)) is too big or too far along the wall.")
      )
    case .openingsOverlap:
      Message(
        title: text("There is no room here"),
        details: text("Doors and windows cannot overlap. Move or remove one first.")
      )
    case .tooSmall:
      Message(title: text("This is too small"), details: text("Check the length and its unit."))
    case .tooLarge:
      Message(title: text("This is too long"), details: text("Check the length and its unit."))
    case .tooMany:
      Message(
        title: text("This room is full"),
        details: text("It has too many walls or openings. Remove some you do not need first.")
      )
    case .tooFewCorners:
      Message(title: text("A room needs three corners"), details: text("Move this corner instead of deleting it."))
    }
  }
}

extension ScanNote {
  static func messages(for notes: [ScanNote], in draft: RoomDraft) -> [Message] {
    func walls(_ pick: (ScanNote) -> UUID?) -> String? {
      let letters = notes.compactMap(pick).compactMap(draft.index(of:)).sorted().map(PlanLabels.letter)
      return letters.isEmpty ? nil : letters.formatted(.list(type: .and))
    }
    var result: [Message] = []
    if let names = walls({ if case .guessedWall(let id) = $0 { id } else { nil } }) {
      result.append(Message(
        title: text("Not seen: \(names)"),
        details: text("The scan had a gap here, so the app closed it with a straight wall. Measure it first.")
      ))
    }
    if let names = walls({ if case .curvedWall(let id) = $0 { id } else { nil } }) {
      result.append(Message(
        title: text("Curved: \(names)"), details: text("The plan shows this wall as a straight line.")
      ))
    }
    if let names = walls({ if case .uncertainWall(let id) = $0 { id } else { nil } }) {
      result.append(Message(
        title: text("Not sure: \(names)"),
        details: text("The camera did not see enough of this wall. Its length may be far off.")
      ))
    }
    if notes.contains(where: { if case .wallsLeftOut = $0 { true } else { false } }) {
      result.append(Message(
        title: text("Some walls are not in the plan"),
        details: text("They do not belong to the outline of this room, such as a pillar or a wall next door.")
      ))
    }
    if notes.contains(where: { if case .openingsLeftOut = $0 { true } else { false } }) {
      result.append(Message(
        title: text("A door or window is missing"),
        details: text("It could not be matched to a wall. You can add it in the plan.")
      ))
    }
    return result
  }
}

extension MeasurementPlacement {
  func measureTitle(in draft: RoomDraft) -> String {
    switch self {
    case .wallLength(let id):
      draft.index(of: id).map { text("Measure wall \(PlanLabels.letter($0))") } ?? text("Measure")
    case .ceilingHeight: text("Measure the ceiling height")
    default: text("Measure")
    }
  }
}
