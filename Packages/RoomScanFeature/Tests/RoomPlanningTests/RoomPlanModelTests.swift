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

  @Test func undoAndRedoAreSaved() {
    var saves: [RoomPlanState] = []
    let model = model { _, new in saves.append(new) }
    let start = model.state
    #expect(model.confirm(.wallLength(model.draft.walls[0].id), .meters(3.9), source: .tape))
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
    let state = model.state
    #expect(!model.confirm(.wallLength(model.draft.walls[0].id), .millimeters(1), source: .tape))
    #expect(model.problem == .tooSmall)
    #expect(model.state == state && !model.canUndo)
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
    model.confirm(.wallLength(model.draft.walls[0].id), .meters(3.9), source: .tape)
    let state = model.state
    let room = Room(id: state.roomID, projectID: state.projectID, name: "", shape: state.draft.shape)
    model.reload(try #require(RoomPlanState(room: room, measurements: state.measurements)))
    #expect(model.canUndo)
    var other = state
    other.dropConfirmation(.wallLength(state.draft.walls[0].id))
    model.reload(other)
    #expect(!model.canUndo && model.state == other)
  }

  @Test func reportsWhenSavingFails() {
    struct Failure: Error {}
    let model = model { _, _ in throw Failure() }
    model.confirm(.wallLength(model.draft.walls[0].id), .meters(3.9), source: .tape)
    #expect(model.saveFailed)
  }
}
