import Foundation
import ScribelineStore
import Testing

@testable import ShoppingFeature

@MainActor
struct ScanModelTests {
  let database: any DatabaseWriter
  let glue = Purchase(projectID: SampleData.floor.id, name: "Glue", quantity: 3, barcode: "4009071035504")
  let more = Purchase(projectID: SampleData.floor.id, name: "Glue for the hall", quantity: 1, barcode: "4009071035504")
  let tape = Purchase(projectID: SampleData.floor.id, name: "Tape")
  let other = Purchase(projectID: SampleData.wardrobe.id, name: "Screws", barcode: "4006381333931")

  init() throws {
    database = try appDatabase()
    try database.write { [glue, tape, other] db in
      try SampleData.insert(in: db)
      try Purchase.insert { [glue, tape, other] }.execute(db)
    }
  }

  private func makeModel(checksOff: Bool = false) async throws -> ScanModel {
    let model = withDependencies {
      $0.defaultDatabase = database
    } operation: {
      ScanModel(projectID: SampleData.floor.id, checksOff: checksOff)
    }
    try await model.$purchases.load()
    return model
  }

  @Test func showsAndChecksOff() async throws {
    let model = try await makeModel()
    model.scan("4009071035504")
    #expect(model.purchase == glue)
    #expect(model.amount == 3)

    model.amount = 2
    model.buy()
    try await model.$purchases.load()
    #expect(model.purchase?.remainingQuantity == 1)
    #expect(model.boughtBefore == 0)

    model.undo()
    try await model.$purchases.load()
    #expect(model.purchase?.remainingQuantity == 3)
    #expect(model.boughtBefore == nil)
  }

  @Test func sameCodeKeepsTheAmountAndUndo() async throws {
    let model = try await makeModel()
    model.scan("4009071035504")
    model.amount = 2
    model.scan("4009071035504")
    #expect(model.amount == 2)

    model.amount = 3
    model.buy()
    try await model.$purchases.load()
    model.scan("4009071035504")
    #expect(model.purchase?.isPurchased == true)
    #expect(model.boughtBefore == 0)
  }

  @Test func nextEntryWithTheSameCodeFollows() async throws {
    try await database.write { db in try Purchase.insert { more }.execute(db) }
    let model = try await makeModel()
    model.scan("4009071035504")
    let first = try #require(model.purchase)
    model.buy()
    try await model.$purchases.load()
    model.scan("4009071035504")
    #expect(model.purchase?.id == first.id)
    #expect(model.boughtBefore == 0)

    let next = try #require(model.next)
    #expect(next.id != first.id)
    model.show(next)
    #expect(model.purchase?.remainingQuantity == next.quantity)
    #expect(model.boughtBefore == nil)
  }

  @Test func checksOffByItself() async throws {
    let model = try await makeModel(checksOff: true)
    model.scan("4009071035504")
    try await model.$purchases.load()
    #expect(model.purchase?.isPurchased == true)
    #expect(model.boughtBefore == 0)

    model.undo()
    try await model.$purchases.load()
    model.scan("4009071035504")
    try await model.$purchases.load()
    #expect(model.purchase?.remainingQuantity == 3)

    model.scan("4006381333931")
    #expect(model.purchase == nil)
    model.link(to: tape)
    try await model.$purchases.load()
    #expect(model.purchase?.id == tape.id)
    #expect(model.purchase?.isPurchased == true)
  }

  @Test func checksOffOnlyOneEntryByItself() async throws {
    try await database.write { db in try Purchase.insert { more }.execute(db) }
    let model = try await makeModel(checksOff: true)
    model.scan("4009071035504")
    try await model.$purchases.load()
    let first = try #require(model.purchase)
    #expect(first.isPurchased)
    model.scan("4009071035504")
    #expect(model.purchase?.id == first.id)
    #expect(model.boughtBefore == 0)

    model.scan("4006381333931")
    model.scan("4009071035504")
    try await model.$purchases.load()
    #expect(model.purchase?.id != first.id)
    #expect(model.purchase?.isPurchased == false)
    #expect(model.boughtBefore == nil)
    #expect(model.checkOffs == 1)
  }

  @Test func undoKeepsWhatWasAlreadyBought() async throws {
    try await database.write { db in try Purchase.buy(1, of: glue.id, in: db) }
    let model = try await makeModel(checksOff: true)
    model.scan("4009071035504")
    try await model.$purchases.load()
    #expect(model.purchase?.isPurchased == true)
    #expect(model.boughtBefore == 1)
    model.undo()
    try await model.$purchases.load()
    #expect(model.purchase?.remainingQuantity == 2)
  }

  @Test func leavesBoughtProductsAlone() async throws {
    try await database.write { db in try Purchase.buy(3, of: glue.id, in: db) }
    let model = try await makeModel(checksOff: true)
    model.scan("4009071035504")
    #expect(model.purchase?.isPurchased == true)
    #expect(model.boughtBefore == nil)
    #expect(model.checkOffs == 0)
  }

  @Test func learnsTheBarcodeOfAnEntry() async throws {
    let model = try await makeModel()
    model.scan("not a code")
    #expect(model.barcode == nil)
    model.scan("4006381333931")
    #expect(model.barcode?.digits == "4006381333931")
    #expect(model.purchase == nil)
    #expect(model.open.map(\.name) == ["Glue", "Tape"])

    model.link(to: tape)
    try await model.$purchases.load()
    #expect(model.purchase?.id == tape.id)
    #expect(model.purchase?.barcode == "4006381333931")

    model.scan("96385074")
    model.link(to: glue)
    try await model.$purchases.load()
    #expect(model.purchase?.id == glue.id)
    model.scan("4009071035504")
    #expect(model.purchase == nil)
  }
}
