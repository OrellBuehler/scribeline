import Foundation
import ScribelineStore
import Testing

@testable import RoomPlanning

@MainActor
@Suite struct RoomPlanModelTests {
  func model(_ saved: @escaping (RoomPlanState, RoomPlanState) throws -> Void = { _, _ in }) -> RoomPlanModel {
    let draft = RoomDraft(corners: ScanFixture.rectangle, height: 2500)
    return RoomPlanModel(
      RoomPlanState(projectID: UUID(), roomID: UUID(), draft: draft, isScanned: false), save: saved
    )
  }

  func arrive(_ model: RoomPlanModel, _ placement: MeasurementPlacement, _ length: Length) throws {
    let state = model.state
    let row = MeasuredLength(
      projectID: state.projectID, roomID: state.roomID, replacesID: state.current(placement)?.id, length: length,
      source: .tape, placement: placement
    )
    let room = Room(id: state.roomID, projectID: state.projectID, name: "", shape: state.draft.shape)
    model.reload(try #require(RoomPlanState(room: room, measurements: state.measurements + [row])))
  }

  func measure(_ model: RoomPlanModel, _ placement: MeasurementPlacement, _ length: Length) throws {
    _ = model.storedRow(for: placement)
    try arrive(model, placement, length)
    model.endMeasuring()
  }

  @Test func undoAndRedoAreSaved() {
    var saves: [RoomPlanState] = []
    let model = model { _, new in saves.append(new) }
    let start = model.state
    model.add(.door, to: model.draft.walls[0].id)
    let changed = model.state
    model.undo()
    #expect(model.state == start && model.canRedo)
    model.redo()
    #expect(model.state == changed && !model.canRedo)
    #expect(saves == [changed, start, changed])
  }

  @Test func aDragIsOneStep() {
    var saves = 0
    let model = model { _, _ in saves += 1 }
    let start = model.state
    let wall = PlanSelection.wall(model.draft.walls[1].id)
    for x in stride(from: 4000.0, through: 4400, by: 50) {
      model.drag(wall, from: Vec2(4000, 1500), to: Vec2(x, 1500), tolerance: 100)
    }
    #expect(saves == 0)
    model.endDrag()
    #expect(saves == 1)
    #expect(abs(model.draft.length(of: 0) - 4400) < 1e-6)
    model.undo()
    #expect(model.state == start)
  }

  @Test func draggingCornersAndOpenings() throws {
    let model = model()
    model.drag(.corner(model.draft.walls[2].id), from: Vec2(4000, 3000), to: Vec2(4203, 3012), tolerance: 50)
    model.endDrag()
    #expect(model.draft.corners[2] == Vec2(4200, 3000))
    model.add(.door, to: model.draft.walls[0].id)
    let door = try #require(model.draft.walls[0].openings.first)
    #expect(model.selection == .opening(door.id))
    model.drag(.opening(door.id), from: .zero, to: Vec2(-9000, 0), tolerance: 50)
    model.endDrag()
    #expect(model.draft.walls[0].openings[0].offset == 0)
  }

  @Test func failedEditsExplainThemselves() {
    let model = model()
    model.edit { draft throws(RoomEditError) in try draft.remove(corner: 0) }
    let state = model.state
    let removed = model.edit { draft throws(RoomEditError) in try draft.remove(corner: 0) }
    #expect(!removed)
    #expect(model.problem == .tooFewCorners)
    #expect(model.state == state)
    model.clearProblem()
    #expect(model.problem == nil)
  }

  @Test func deletingClearsTheSelection() throws {
    let model = model()
    model.splitWall(model.draft.walls[0].id)
    let corner = try #require(model.selection)
    #expect(model.draft.corners.count == 5)
    model.deleteSelection()
    #expect(model.selection == nil && model.draft.corners.count == 4)
    #expect(!model.draft.contains(corner))
  }

  @Test func reloadIgnoresItsOwnChanges() throws {
    let model = model()
    model.add(.window, to: model.draft.walls[0].id)
    let state = model.state
    let room = Room(id: state.roomID, projectID: state.projectID, name: "", shape: state.draft.shape)
    let loose = MeasuredLength(projectID: state.projectID, roomID: state.roomID, length: .meters(1), source: .tape)
    model.reload(try #require(RoomPlanState(room: room, measurements: state.measurements + [loose])))
    #expect(model.canUndo)
    model.reload(try #require(RoomPlanState(room: room, measurements: state.measurements + [loose])))
    let placement = MeasurementPlacement.wallLength(model.draft.walls[1].id)
    _ = model.storedRow(for: placement)
    let row = MeasuredLength(
      projectID: state.projectID, roomID: state.roomID, replacesID: model.state.current(placement)?.id,
      length: .meters(3.1), source: .tape, placement: placement
    )
    model.reload(try #require(RoomPlanState(room: room, measurements: model.state.measurements + [loose, row])))
    #expect(model.state.isConfirmed(placement) && model.canUndo)
    model.undo()
    model.undo()
    #expect(!model.canUndo && model.draft.walls[0].openings.isEmpty)
  }

  @Test func onlyMeasurementsFromTheSheetCanBeUndone() throws {
    let model = model()
    let start = model.state
    let placement = MeasurementPlacement.wallLength(model.draft.walls[0].id)
    try measure(model, placement, .meters(39))
    #expect(abs(model.draft.length(of: 0) - 39_000) < 1e-6)
    model.undo()
    #expect(model.state == start)
    model.redo()
    #expect(model.state.isConfirmed(placement))
    model.undo()

    _ = model.storedRow(for: placement)
    model.endMeasuring()
    try arrive(model, placement, .meters(3.9))
    #expect(!model.canUndo)
  }

  @Test func deletingAMeasurementBringsTheEstimateBack() throws {
    let model = model()
    let placement = MeasurementPlacement.wallLength(model.draft.walls[0].id)
    try measure(model, placement, .meters(3.9))
    let state = model.state
    let room = Room(id: state.roomID, projectID: state.projectID, name: "", shape: state.draft.shape)
    let left = state.measurements.filter { $0.source != .tape }
    model.reload(try #require(RoomPlanState(room: room, measurements: left)))
    #expect(!model.canUndo && !model.state.isConfirmed(placement))
    #expect(model.state.displayed(placement)?.length == .meters(3.9))
  }

  @Test func aNewCornerDoesNotCutADoor() throws {
    let model = model()
    let wall = model.draft.walls[0].id
    model.add(.door, to: wall)
    let door = try #require(model.draft.walls[0].openings.first)
    model.splitWall(wall)
    #expect(model.draft.corners.count == 5)
    #expect(model.draft.opening(door.id)?.opening.width == door.width)
    let offset = model.draft.length(of: 0)
    #expect(offset == door.offset || offset == door.end)
  }

  @Test func nudgingMovesWallsOutwards() {
    let model = model()
    for wall in model.draft.walls {
      let area = model.draft.area
      model.nudge(.wall(wall.id), by: 10)
      #expect(model.draft.area > area)
    }
    model.add(.window, to: model.draft.walls[2].id)
    let window = model.draft.walls[2].openings[0]
    model.nudge(.opening(window.id), by: -10)
    #expect(model.draft.walls[2].openings[0].offset == window.offset - 10)
  }

  @Test func reportsWhenSavingFails() {
    struct Failure: Error {}
    let model = model { _, _ in throw Failure() }
    model.add(.door, to: model.draft.walls[0].id)
    #expect(model.saveFailed)
  }
}
