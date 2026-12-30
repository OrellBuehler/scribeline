import Foundation
import ScribelineStore

public enum PlanLabels {
  public static func letter(_ index: Int) -> String {
    let letter = String(UnicodeScalar(UInt8(65 + index % 26)))
    return index < 26 ? letter : Self.letter(index / 26 - 1) + letter
  }

  public static func text(for placement: MeasurementPlacement, in draft: RoomDraft) -> String {
    switch placement {
    case .ceilingHeight:
      return localized("Ceiling height")
    case .wallLength(let id):
      return wall(id, in: draft)
    case .wallStartHeight(let id):
      return localized("\(wall(id, in: draft)), height on the left")
    case .wallEndHeight(let id):
      return localized("\(wall(id, in: draft)), height on the right")
    case .openingOffset(let id):
      return localized("\(opening(id, in: draft)), distance from the left corner")
    case .openingWidth(let id):
      return localized("\(opening(id, in: draft)), width")
    case .openingHeight(let id):
      return localized("\(opening(id, in: draft)), height")
    case .openingSillHeight(let id):
      return localized("\(opening(id, in: draft)), height above the floor")
    case .roomLine, .pageLine, .unknown:
      return ""
    }
  }

  static func isAutomatic(_ label: String, for placement: MeasurementPlacement, in draft: RoomDraft) -> Bool {
    label.isEmpty || label == text(for: placement, in: draft)
      || Bundle.module.localizations.contains { language in
        label == LabelLanguage.$current.withValue(language) { text(for: placement, in: draft) }
      }
  }

  public static func wall(_ id: Wall.ID, in draft: RoomDraft) -> String {
    guard let index = draft.index(of: id) else { return "" }
    return localized("Wall \(letter(index))")
  }

  public static func opening(_ id: Opening.ID, in draft: RoomDraft) -> String {
    guard let (wall, opening) = draft.opening(id) else { return "" }
    let same = draft.walls.flatMap(\.openings).filter { $0.kind == opening.kind }
    let number = (same.firstIndex { $0.id == id } ?? 0) + 1
    let name = same.count > 1 ? "\(self.name(opening.kind)) \(number)" : self.name(opening.kind)
    return localized("\(name) in wall \(letter(wall))")
  }

  public static func name(_ kind: OpeningKind) -> String {
    switch kind {
    case .door: localized("Door")
    case .window: localized("Window")
    case .passage: localized("Passage")
    }
  }
}
