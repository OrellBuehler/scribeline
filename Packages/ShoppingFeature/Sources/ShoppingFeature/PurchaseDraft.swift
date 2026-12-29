import Foundation
import ScribelineStore

struct PurchaseDraft: Equatable {
  var name = ""
  var quantity = "1"
  var bought = ""
  var unit = ""
  var shop = ""
  var price = ""
  var currency = Locale.autoupdatingCurrent.currency?.identifier ?? "CHF"
  var link = ""
  var barcode = ""
  var brand = ""
  var articleNumber = ""
  var details = ""

  init(barcode: Barcode? = nil) {
    self.barcode = barcode?.digits ?? ""
  }

  init(_ product: Product) {
    name = product.name
    shop = product.shop
    price = product.priceInCents.map(Self.text) ?? ""
    currency = product.currency ?? currency
    link = product.link?.absoluteString ?? ""
    barcode = product.barcode?.digits ?? ""
    brand = product.brand
    articleNumber = product.articleNumber
    details = product.details
  }

  init(_ purchase: Purchase) {
    name = purchase.name
    quantity = Amount.format(purchase.quantity)
    bought = purchase.boughtQuantity > 0 ? Amount.format(purchase.boughtQuantity) : ""
    unit = purchase.unit == "pack" ? "packs" : purchase.unit
    shop = purchase.shop
    price = purchase.priceInCents.map(Self.text) ?? ""
    currency = purchase.currency ?? currency
    link = purchase.link?.absoluteString ?? ""
    barcode = purchase.barcode ?? ""
    brand = purchase.brand
    articleNumber = purchase.articleNumber
    details = purchase.details
  }

  enum Field: Hashable {
    case name, quantity, bought, price, link, barcode
  }

  var problems: Set<Field> {
    var problems: Set<Field> = []
    if name.trimmed.isEmpty { problems.insert(.name) }
    if Amount.parse(quantity) == nil { problems.insert(.quantity) }
    if boughtQuantity == nil { problems.insert(.bought) }
    if !price.trimmed.isEmpty, Product.cents(price) == nil { problems.insert(.price) }
    if !link.trimmed.isEmpty, URL(shopLink: link) == nil { problems.insert(.link) }
    if !barcode.trimmed.isEmpty, Barcode(barcode) == nil { problems.insert(.barcode) }
    return problems
  }

  private static var fields: [WritableKeyPath<PurchaseDraft, String>] {
    [\.name, \.quantity, \.bought, \.unit, \.shop, \.price, \.currency, \.link, \.barcode, \.brand, \.articleNumber, \.details]
  }

  private var boughtQuantity: Double? {
    ["", "0"].contains(bought.withLatinDigits.trimmed) ? 0 : Amount.parse(bought)
  }

  mutating func adopt(_ new: PurchaseDraft, over old: PurchaseDraft) {
    for field in [\PurchaseDraft.name, \.brand, \.articleNumber, \.details] where self[keyPath: field] == old[keyPath: field] {
      self[keyPath: field] = new[keyPath: field]
    }
  }

  func applied(to purchase: Purchase, at date: Date = Date()) -> Purchase? {
    guard problems.isEmpty, let quantity = Amount.parse(quantity), let boughtQuantity else { return nil }
    var result = purchase
    result.name = name.trimmed
    result.unit = unit.trimmed
    result.shop = shop.trimmed
    result.priceInCents = Product.cents(price)
    result.currency = result.priceInCents == nil ? nil : currency
    result.link = URL(shopLink: link)
    result.barcode = Barcode(barcode)?.digits
    result.brand = brand.trimmed
    result.articleNumber = articleNumber.trimmed
    result.details = details.trimmed
    let before = Self(purchase)
    if self.quantity != before.quantity || bought != before.bought {
      result.quantity = quantity
      result.purchasedQuantity = boughtQuantity
      result.purchasedAt = boughtQuantity >= quantity ? purchase.purchasedAt ?? date : nil
    }
    return result
  }

  func add(to projectID: Project.ID, in db: Database) throws -> Purchase? {
    guard let purchase = applied(to: Purchase(projectID: projectID, name: "")) else { return nil }
    try Purchase.insert { purchase }.execute(db)
    return purchase
  }

  func save(_ id: Purchase.ID, openedWith opened: PurchaseDraft, in db: Database) throws -> Purchase? {
    guard let stored = try Purchase.find(id).fetchOne(db) else { return nil }
    var merged = Self(stored)
    for field in Self.fields where self[keyPath: field] != opened[keyPath: field] {
      merged[keyPath: field] = self[keyPath: field]
    }
    guard let purchase = merged.applied(to: stored) else { return nil }
    try Purchase.find(id).update {
      $0.name = purchase.name
      $0.quantity = purchase.quantity
      $0.unit = purchase.unit
      $0.shop = purchase.shop
      $0.priceInCents = #bind(purchase.priceInCents)
      $0.currency = #bind(purchase.currency)
      $0.link = #bind(purchase.link)
      $0.barcode = #bind(purchase.barcode)
      $0.brand = purchase.brand
      $0.articleNumber = purchase.articleNumber
      $0.details = purchase.details
      $0.purchasedQuantity = purchase.purchasedQuantity
      $0.purchasedAt = #bind(purchase.purchasedAt)
    }
    .execute(db)
    return purchase
  }

  private static func text(_ cents: Int) -> String {
    (Double(cents) / 100).formatted(.number.precision(.fractionLength(2)).grouping(.never))
  }
}

extension String {
  var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
