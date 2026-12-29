import Foundation
import ScribelineStore
import Testing

@testable import ShoppingFeature

struct ShoppingListTests {
  let database: any DatabaseWriter
  let projectID = SampleData.floor.id

  init() throws {
    database = try appDatabase()
    try database.write(SampleData.insert)
  }

  @Test func groupsByShopAndPutsBoughtLast() {
    let purchases = [
      Purchase(projectID: projectID, name: "Screws", shop: ""),
      Purchase(projectID: projectID, name: "Glue 10", shop: "OBI"),
      Purchase(projectID: projectID, name: "Glue 9", shop: "obi"),
      Purchase(projectID: projectID, name: "Saw", shop: "Hornbach"),
      Purchase(projectID: projectID, name: "Tape", shop: "OBI", purchasedAt: Date()),
    ]
    let list = ShoppingList(purchases)
    #expect(list.shops.map(\.id) == ["hornbach", "obi", ""])
    #expect(list.shops[1].purchases.map(\.name) == ["Glue 9", "Glue 10"])
    #expect(list.bought.map(\.name) == ["Tape"])
    #expect(list.count == 5)
  }

  @Test func buysInParts() throws {
    let packs = Purchase(projectID: projectID, name: "Oak", quantity: 6, unit: "packs")
    try database.write { db in
      try Purchase.insert { packs }.execute(db)
      try Purchase.checkOff(packs.id, amount: 4, in: db)
      var stored = try #require(try Purchase.find(packs.id).fetchOne(db))
      #expect(stored.remainingQuantity == 2)
      #expect(!stored.isPurchased)

      try Purchase.checkOff(packs.id, in: db)
      stored = try #require(try Purchase.find(packs.id).fetchOne(db))
      #expect(stored.remainingQuantity == 0)
      #expect(stored.isPurchased)
      #expect(stored.purchasedQuantity == 6)

      try Purchase.checkOff(packs.id, amount: 3, in: db)
      #expect(try Purchase.find(packs.id).fetchOne(db)?.purchasedQuantity == 6)

      try Purchase.putBack(packs.id, in: db)
      stored = try #require(try Purchase.find(packs.id).fetchOne(db))
      #expect(stored.remainingQuantity == 6)
    }
  }

  @Test func buyingMoreThanNeededCompletesTheEntry() throws {
    let glue = Purchase(projectID: projectID, name: "Glue", quantity: 0.3, unit: "kg")
    try database.write { db in
      try Purchase.insert { glue }.execute(db)
      for _ in 0..<3 { try Purchase.checkOff(glue.id, amount: 0.1, in: db) }
      #expect(try Purchase.find(glue.id).fetchOne(db)?.isPurchased == true)
      try Purchase.putBack(glue.id, in: db)
      try Purchase.checkOff(glue.id, amount: 1, in: db)
      #expect(try Purchase.find(glue.id).fetchOne(db)?.purchasedQuantity == 1)
    }
  }

  @Test(arguments: [("2", 2.0), ("2,5", 2.5), (" 0.75 ", 0.75), ("100000", 100_000)])
  func amounts(text: String, amount: Double) {
    #expect(Amount.parse(text) == amount)
  }

  @Test(arguments: ["", "0", "-1", "1e3", "1.2.3", "a", ".", "100001", "inf"])
  func noAmounts(text: String) {
    #expect(Amount.parse(text) == nil)
  }

  @Test func formatsAmountsWithoutGrouping() {
    #expect(Amount.format(1234.5, locale: Locale(identifier: "de_DE")) == "1234,5")
    #expect(Amount.format(6, locale: Locale(identifier: "en_US")) == "6")
  }
}
