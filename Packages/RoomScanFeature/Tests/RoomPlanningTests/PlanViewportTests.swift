import Testing

@testable import RoomPlanning

@Suite struct PlanViewportTests {
  let draft = RoomDraft(corners: ScanFixture.rectangle, height: 2500)

  @Test func fitsAndConvertsBothWays() {
    let view = PlanViewport(fitting: draft.bounds, in: Vec2(360, 400), padding: 40)
    #expect(abs(view.scale - 0.07) < 1e-9)
    #expect(view.toScreen(Vec2(2000, 1500)).distance(to: Vec2(180, 200)) < 1e-9)
    #expect(view.toPlan(view.toScreen(Vec2(123, 456))).distance(to: Vec2(123, 456)) < 1e-9)
  }

  @Test func zoomKeepsTheAnchorInPlace() {
    let view = PlanViewport(fitting: draft.bounds, in: Vec2(360, 400), padding: 40)
    let zoomed = view.zoomed(by: 3, around: Vec2(100, 90), limits: 0.01...0.1)
    #expect(zoomed.scale == 0.1)
    #expect(zoomed.toPlan(Vec2(100, 90)).distance(to: view.toPlan(Vec2(100, 90))) < 1e-9)
  }

  @Test func aPictureCannotLeaveTheScreen() {
    let size = Vec2(400, 600)
    let picture = Vec2(800, 600)
    #expect(PlanViewport(scale: 0.5, offset: Vec2(90, -40)).filled(with: picture, in: size).offset == Vec2(0, 150))
    #expect(PlanViewport(scale: 2, offset: Vec2(50, -9000)).filled(with: picture, in: size).offset == Vec2(0, -600))
    #expect(PlanViewport(scale: 2, offset: Vec2(-300, -100)).filled(with: picture, in: size).offset == Vec2(-300, -100))
  }

  @Test func selectsWhatIsUnderTheFinger() throws {
    var draft = draft
    let door = OpeningDraft(kind: .door, offset: 1000, width: 900, height: 2000, sill: 0)
    try draft.put(door, on: 0)
    #expect(draft.selection(at: Vec2(500, 60), tolerance: 200) == .wall(draft.walls[0].id))
    #expect(draft.selection(at: Vec2(1400, 60), tolerance: 200) == .opening(door.id))
    #expect(draft.selection(at: Vec2(3950, 2980), tolerance: 200) == .corner(draft.walls[2].id))
    #expect(draft.selection(at: Vec2(2000, 1500), tolerance: 200) == nil)
  }
}
