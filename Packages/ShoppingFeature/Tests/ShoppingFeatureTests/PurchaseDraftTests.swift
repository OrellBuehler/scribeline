import Foundation
import ScribelineStore
import Testing

@testable import ShoppingFeature

struct PurchaseDraftTests {
  let database: any DatabaseWriter
  let projectID = SampleData.floor.id

  init() throws {
    database = try appDatabase()
    try database.write(SampleData.insert)
  }

  @Test func productBecomesAPurchase() throws {
    let product = Product(
      name: "Glue", brand: "Glueco", articleNumber: "1", details: "9 kg", barcode: Barcode("4009071035504"),
      priceInCents: 6699, currency: "EUR", shop: "OBI", link: URL(string: "https://shop.example/a?b=1"))
    var draft = PurchaseDraft(product)
    draft.quantity = "2,5"
    draft.unit = "kg"
    let result = try database.write { [draft] db in try draft.add(to: projectID, in: db) }
    let added = try #require(result)
    let found = try database.read { db in try Purchase.find(added.id).fetchOne(db) }
    let stored = try #require(found)
    #expect(stored == added)
    #expect(stored.quantity == 2.5)
    #expect(stored.barcode == "4009071035504")
    #expect(stored.priceInCents == 6699)
    #expect(stored.currency == "EUR")
    #expect(stored.link == product.link)

    let reopened = PurchaseDraft(stored)
    #expect(reopened.applied(to: stored) == stored)
  }

  @Test func namesProblems() {
    var draft = PurchaseDraft()
    #expect(draft.problems == [.name])
    draft.name = "Glue"
    #expect(draft.problems.isEmpty)
    draft.quantity = "0"
    draft.price = "cheap"
    draft.link = "glue"
    draft.barcode = "123"
    #expect(draft.problems == [.quantity, .price, .link, .barcode])
    #expect(draft.applied(to: Purchase(projectID: projectID, name: "")) == nil)
  }

  @Test func savingKeepsWhatWasBought() throws {
    let packs = Purchase(projectID: projectID, name: "Oak", quantity: 6, unit: "pack")
    try database.write { db in
      try Purchase.insert { packs }.execute(db)
      try Purchase.toggle(packs.id, in: db)

      var draft = PurchaseDraft(try #require(try Purchase.find(packs.id).fetchOne(db)))
      draft.name = "Oak planks"
      var saved = try #require(try draft.save(packs.id, in: db))
      #expect(saved.isPurchased)

      draft.quantity = "8"
      saved = try #require(try draft.save(packs.id, in: db))
      #expect(saved.remainingQuantity == 2)
      #expect(try Purchase.find(packs.id).fetchOne(db) == saved)

      draft.quantity = "5"
      saved = try #require(try draft.save(packs.id, in: db))
      #expect(saved.isPurchased)
      #expect(saved.purchasedQuantity == 6)

      draft = PurchaseDraft(saved)
      #expect(draft.bought == "6")
      draft.bought = "2"
      saved = try #require(try draft.save(packs.id, in: db))
      #expect(saved.remainingQuantity == 3)
      draft.bought = ""
      #expect(try draft.save(packs.id, in: db)?.remainingQuantity == 5)
      draft.bought = "some"
      #expect(draft.problems == [.bought])
    }
  }

  @Test func savingADeletedPurchaseDoesNothing() throws {
    var draft = PurchaseDraft()
    draft.name = "Glue"
    let saved = try database.write { [draft] db in try draft.save(UUID(), in: db) }
    #expect(saved == nil)
    let count = try database.read { db in try Purchase.fetchCount(db) }
    #expect(count == 0)
  }

  @Test func adoptingKeepsWhatWasTyped() {
    let old = PurchaseDraft(Product(name: "Buy glue online", details: "Long"))
    let new = PurchaseDraft(Product(name: "Glue", brand: "Glueco", details: "9 kg"))
    var draft = old
    draft.name = "My glue"
    draft.quantity = "3"
    draft.adopt(new, over: old)
    #expect(draft.name == "My glue")
    #expect(draft.quantity == "3")
    #expect(draft.brand == "Glueco")
    #expect(draft.details == "9 kg")
  }
}
