import Foundation
import ScribelineStore
import Testing

@testable import FloorPlanner

@MainActor
struct FloorPlannerModelTests {
  let database: any DatabaseWriter
  let room = SampleData.livingRoom

  init() throws {
    database = try appDatabase()
    try database.write(SampleData.insert)
  }

  private func makeModel() -> FloorPlannerModel {
    withDependencies {
      $0.defaultDatabase = database
    } operation: {
      FloorPlannerModel(roomID: room.id)
    }
  }

  private func fill(_ model: FloorPlannerModel) {
    model.draft.boardLength = "1285"
    model.draft.boardWidth = "192"
    model.draft.boardsPerPack = "9"
  }

  private func confirmWalls() throws {
    try database.write { db in
      for segment in room.shape!.segments {
        try MeasuredLength.insert {
          MeasuredLength(
            projectID: room.projectID, roomID: room.id, length: segment.length, source: .tape,
            placement: .wallLength(segment.id))
        }
        .execute(db)
      }
    }
  }

  @Test func newRoomStartsEmpty() async {
    let model = makeModel()
    await model.calculate()
    #expect(model.draft == FloorCoveringDraft())
    #expect(model.result == nil)
    #expect(model.plan == nil)
  }

  @Test func filledDraftGivesAPlanAndIsRestored() async throws {
    let model = makeModel()
    fill(model)
    model.draft.name = "Oak"
    model.draft.direction = .diagonal
    model.save()
    await model.calculate()
    #expect(model.plan?.direction == .diagonal)
    #expect(try #require(model.plan).packs > 0)

    let reopened = makeModel()
    #expect(reopened.draft == model.draft)
  }

  @Test func editsReplaceTheSavedCovering() throws {
    let model = makeModel()
    fill(model)
    model.save()
    model.draft.boardWidth = "240"
    model.draft.direction = .crosswise
    model.save()
    let saved = try database.read { db in try FloorCovering.fetchAll(db) }
    #expect(saved.map(\.boardWidth) == [.millimeters(240)])
    #expect(saved.map(\.direction) == [.crosswise])
  }

  @Test func directionFromANewerVersionSurvivesOtherEdits() throws {
    let model = makeModel()
    fill(model)
    model.save()
    try database.write { db in try db.execute(sql: #"UPDATE "floorCoverings" SET "direction" = 'herringbone'"#) }
    let reopened = makeModel()
    reopened.draft.name = "Oak"
    reopened.save()
    let direction = try database.read { db in
      try String.fetchOne(db, sql: #"SELECT "direction" FROM "floorCoverings""#)
    }
    #expect(direction == "herringbone")
  }

  @Test func valuesSyncedMeanwhileAreKept() throws {
    let model = makeModel()
    fill(model)
    model.save()
    try database.write { db in
      try FloorCovering.find(room.id).update { $0.boardsPerPack = 7 }.execute(db)
    }
    model.save()
    model.draft.name = "Oak"
    model.save()
    let saved = try #require(try database.read { db in try FloorCovering.find(room.id).fetchOne(db) })
    #expect(saved.boardsPerPack == 7)
    #expect(saved.name == "Oak")
  }

  @Test func coveringThatArrivesWhileOpenIsShown() throws {
    let model = makeModel()
    let other = makeModel()
    fill(other)
    other.draft.direction = .crosswise
    other.save()
    let purchase = Purchase(projectID: room.projectID, name: "Oak")
    try database.write { db in
      try Purchase.insert { purchase }.execute(db)
      try FloorCovering.find(room.id).update { $0.purchaseID = #bind(purchase.id) }.execute(db)
    }

    fill(model)
    model.draft.boardsPerPack = "5"
    model.save()
    let merged = try #require(try database.read { db in try FloorCovering.find(room.id).fetchOne(db) })
    #expect(merged.purchaseID == purchase.id)
    #expect(merged.boardsPerPack == 5)

    other.reload()
    #expect(other.draft.boardsPerPack == "5")
  }

  @Test func reloadKeepsUnsavedTyping() throws {
    let model = makeModel()
    fill(model)
    model.save()
    let width = model.draft.boardWidth
    model.draft.boardWidth = ""
    model.draft.boardsPerPack = "6"
    try database.write { db in
      try FloorCovering.find(room.id).update { $0.reservePercent = 12 }.execute(db)
    }
    model.reload()
    #expect(model.draft.boardWidth == "")
    #expect(model.draft.boardsPerPack == "6")

    model.draft.boardWidth = width
    model.save()
    model.reload()
    #expect(model.draft.boardsPerPack == "6")
    #expect(model.draft.reservePercent == 12)
  }

  @Test func reloadKeepsTheTypedUnit() {
    let model = makeModel()
    fill(model)
    model.draft.boardWidth = "14.7 cm"
    model.save()
    model.reload()
    #expect(model.input?.covering.boardWidth == .millimeters(147))
    #expect(model.draft.boardWidth == "14.7 cm")
  }

  @Test func coveringOutsideTheLimitsIsShownAndKept() throws {
    var covering = FloorCovering(
      roomID: room.id, name: "Oak", boardLength: .millimeters(1285), boardWidth: .millimeters(192), boardsPerPack: 1001)
    covering.direction = .crosswise
    covering.wallGap = .millimeters(15)
    try database.write { [covering] db in try FloorCovering.insert { covering }.execute(db) }

    let model = makeModel()
    #expect(model.draft == FloorCoveringDraft(covering))
    model.draft.boardsPerPack = "9"
    model.save()
    covering.boardsPerPack = 9
    #expect(try database.read { db in try FloorCovering.find(room.id).fetchOne(db) } == covering)
  }

  @Test func estimatedRoomDoesNotReachTheShoppingList() async throws {
    let model = makeModel()
    fill(model)
    await model.calculate()
    #expect(model.status == .estimated)
    model.addToShoppingList(name: "Oak", unit: "packs")
    let count = try await database.read { db in try Purchase.fetchCount(db) }
    #expect(count == 0)
  }

  @Test func shoppingListEntryIsUpdatedInsteadOfDuplicated() async throws {
    try confirmWalls()
    let model = makeModel()
    #expect(model.status == .confirmed)
    fill(model)
    await model.calculate()
    let packs = try #require(model.plan).packs
    model.addToShoppingList(name: "Oak", unit: "packs")
    try await model.$purchase.load()
    #expect(model.purchase?.quantity == Double(packs))
    #expect(model.purchase?.projectID == room.projectID)

    model.draft.boardsPerPack = "5"
    await model.calculate()
    model.addToShoppingList(name: "Oak", unit: "packs")
    let purchases = try await database.read { db in try Purchase.fetchAll(db) }
    #expect(purchases.count == 1)
    #expect(purchases[0].quantity > Double(packs))

    try await database.write { db in
      try Purchase.find(purchases[0].id).update { $0.purchasedAt = #bind(Date()) }.execute(db)
    }
    model.draft.boardsPerPack = "9"
    await model.calculate()
    model.addToShoppingList(name: "Oak", unit: "packs")
    let bought = try await database.read { db in try Purchase.fetchAll(db) }
    #expect(bought.map(\.quantity) == [purchases[0].quantity])
  }
}
