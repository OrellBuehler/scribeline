import Foundation
import ScribelineCore
import Testing

@testable import FloorPlanner

struct FloorCoveringDraftTests {
  let roomID = UUID()

  private var filled: FloorCoveringDraft {
    var draft = FloorCoveringDraft()
    draft.boardLength = "1285"
    draft.boardWidth = "19,2 cm"
    draft.boardsPerPack = " 9 "
    return draft
  }

  @Test func emptyDraftHasNoCovering() {
    #expect(FloorCoveringDraft().covering(for: roomID) == nil)
  }

  @Test func filledDraftUsesTheDefaults() {
    let covering = FloorCovering(
      roomID: roomID, boardLength: .millimeters(1285), boardWidth: .millimeters(192), boardsPerPack: 9)
    #expect(filled.covering(for: roomID) == covering)
  }

  @Test(arguments: ["", "abc", "0", "-5"])
  func unusableWidthHasNoCovering(text: String) {
    var draft = filled
    draft.boardWidth = text
    #expect(draft.covering(for: roomID) == nil)
  }

  @Test(arguments: ["en_US", "de_CH", "de_DE"])
  func savedCoveringSurvivesEditing(locale: String) {
    let covering = FloorCovering(
      roomID: roomID,
      name: "Oak",
      boardLength: .millimeters(1285.5),
      boardWidth: .millimeters(192),
      boardsPerPack: 9,
      direction: .diagonal,
      wallGap: .millimeters(12.5),
      reservePercent: 8,
      purchaseID: UUID()
    )
    let draft = FloorCoveringDraft(covering, locale: Locale(identifier: locale))
    #expect(draft.covering(for: roomID, purchaseID: covering.purchaseID) == covering)
  }
}

struct OutlineStatusTests {
  let projectID = UUID()
  let rectangle = RoomShape.rectangle(width: .meters(5), depth: .meters(4), height: .meters(2.4))

  private func measured(
    _ wall: Int, of shape: RoomShape, source: MeasurementSource = .tape, error: Double = 0, replaces: UUID? = nil
  ) -> MeasuredLength {
    let segment = shape.segments[wall]
    return MeasuredLength(
      projectID: projectID,
      replacesID: replaces,
      length: segment.length + .millimeters(error),
      source: source,
      placement: .wallLength(segment.id)
    )
  }

  @Test func scannedRoomIsEstimated() {
    #expect(rectangle.outlineStatus(measurements: []) == .estimated)
    let scanned = (0..<4).map { measured($0, of: rectangle, source: .scan) }
    #expect(rectangle.outlineStatus(measurements: scanned) == .estimated)
  }

  @Test func lengthAndWidthConfirmARectangle() {
    let both = [measured(0, of: rectangle), measured(1, of: rectangle, source: .laser)]
    #expect(rectangle.outlineStatus(measurements: both) == .confirmed)
    #expect(rectangle.outlineStatus(measurements: [both[0]]) == .estimated)
    let opposite = [measured(0, of: rectangle), measured(2, of: rectangle)]
    #expect(rectangle.outlineStatus(measurements: opposite) == .estimated)
  }

  @Test func measurementMustMatchTheDrawnWall() {
    let first = measured(0, of: rectangle)
    #expect(rectangle.outlineStatus(measurements: [first, measured(1, of: rectangle, error: 2)]) == .confirmed)
    #expect(rectangle.outlineStatus(measurements: [first, measured(1, of: rectangle, error: 3)]) == .estimated)
  }

  @Test func contradictingWallIsNotIgnored() {
    let walls = [0, 1, 2].map { measured($0, of: rectangle) }
    #expect(rectangle.outlineStatus(measurements: walls + [measured(3, of: rectangle, error: -500)]) == .estimated)
  }

  @Test func replacedMeasurementDoesNotCount() {
    let old = measured(1, of: rectangle)
    let new = measured(1, of: rectangle, error: 50, replaces: old.id)
    #expect(rectangle.outlineStatus(measurements: [measured(0, of: rectangle), old, new]) == .estimated)
  }

  @Test func lShapeNeedsFourWalls() {
    let corners = [(0, 0), (5, 0), (5, 2), (3, 2), (3, 4), (0, 4)]
    let shape = RoomShape(
      walls: corners.map {
        Wall(start: RoomPoint(x: .meters(Double($0.0)), y: .meters(Double($0.1))), height: .meters(2.4))
      })
    let measurements = (0..<4).map { measured($0, of: shape) }
    #expect(shape.outlineStatus(measurements: measurements) == .confirmed)
    #expect(shape.outlineStatus(measurements: Array(measurements.dropLast())) == .estimated)
  }
}
