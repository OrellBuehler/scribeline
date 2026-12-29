import Foundation
import ScribelineStore

@testable import RoomPlanning

extension RoomPlanState {
  mutating func editSomething(using generator: inout SeededGenerator) {
    let wall = draft.walls.indices.randomElement(using: &generator)!
    switch Int.random(in: 0..<11, using: &generator) {
    case 0: try? edit { draft throws(RoomEditError) in try draft.split(wall: wall, at: draft.length(of: wall) * 0.4) }
    case 1: try? edit { draft throws(RoomEditError) in try draft.remove(corner: wall) }
    case 2:
      if let moved = draft.moving(wall: wall, by: Double.random(in: -300...300, using: &generator)) {
        try? edit { $0 = moved }
      }
    case 3:
      let target = draft.corners[wall] + Vec2(
        Double.random(in: -200...200, using: &generator), Double.random(in: -200...200, using: &generator)
      )
      if let moved = draft.moving(corner: wall, to: target) { try? edit { $0 = moved } }
    case 4:
      if let opening = draft.newOpening(.window, on: wall) {
        try? edit { draft throws(RoomEditError) in try draft.put(opening, on: wall) }
      }
    case 5:
      if let opening = draft.walls[wall].openings.randomElement(using: &generator) {
        try? edit { $0.remove(opening: opening.id) }
      }
    case 6: try? edit { draft throws(RoomEditError) in try draft.squareUp() }
    case 7: try? edit { draft throws(RoomEditError) in try draft.split(wall: wall, at: draft.middle(of: wall)) }
    default:
      let all = placements + draft.walls.flatMap(\.openings).flatMap {
        [.openingOffset($0.id), .openingSillHeight($0.id)]
      }
      let placement = all.randomElement(using: &generator)!
      let value = self.value(of: placement)! + Double.random(in: -20...20, using: &generator)
      let length = Length(roundingMillimeters: value)
      if Bool.random(using: &generator) {
        try? confirm(placement, length, source: .laser)
      } else {
        let room = Room(id: roomID, projectID: projectID, name: "", shape: draft.shape, scannedAt: Date())
        self = RoomPlanState(room: room, measurements: measurements + [MeasuredLength(
          projectID: projectID, roomID: roomID, replacesID: current(placement)?.id, length: length, source: .tape,
          placement: placement
        )])!
      }
    }
  }
}
