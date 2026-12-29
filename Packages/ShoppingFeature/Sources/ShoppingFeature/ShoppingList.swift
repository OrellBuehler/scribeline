import Foundation
import ScribelineStore

struct ShoppingList: Equatable {
  struct Shop: Identifiable, Equatable {
    let name: String
    var purchases: [Purchase]

    var id: String { name.lowercased() }
  }

  private(set) var shops: [Shop] = []
  private(set) var bought: [Purchase] = []

  init(_ purchases: [Purchase]) {
    let sorted = purchases.sorted {
      let order = $0.name.localizedStandardCompare($1.name)
      return order == .orderedSame ? $0.id.uuidString < $1.id.uuidString : order == .orderedAscending
    }
    bought = sorted.filter { $0.remainingQuantity == 0 }
    for purchase in sorted where purchase.remainingQuantity > 0 {
      let shop = Shop(name: purchase.shop, purchases: [purchase])
      if let index = shops.firstIndex(where: { $0.id == shop.id }) {
        shops[index].purchases.append(purchase)
      } else {
        shops.append(shop)
      }
    }
    shops.sort {
      if $0.name.isEmpty || $1.name.isEmpty { return !$0.name.isEmpty }
      return $0.name.localizedStandardCompare($1.name) == .orderedAscending
    }
  }

  var count: Int { bought.count + shops.reduce(0) { $0 + $1.purchases.count } }
}

extension Purchase {
  var boughtQuantity: Double { isPurchased ? Swift.max(purchasedQuantity, quantity) : purchasedQuantity }

  static func toggle(_ id: ID, at date: Date = Date(), in db: Database) throws {
    guard let purchase = try find(id).fetchOne(db) else { return }
    if purchase.remainingQuantity > 0 {
      try find(id).update { $0.purchasedAt = #bind(date) }.execute(db)
    } else {
      let isInParts = purchase.purchasedQuantity < purchase.quantity
      try setBought(id, to: isInParts ? purchase.purchasedQuantity : 0, in: db)
    }
  }

  static func buy(_ amount: Double, of id: ID, at date: Date = Date(), in db: Database) throws {
    guard let purchase = try find(id).fetchOne(db), purchase.remainingQuantity > 0 else { return }
    let bought = purchase.purchasedQuantity + amount
    let isComplete = bought >= purchase.quantity - 0.000_1
    try find(id).update {
      $0.purchasedQuantity = isComplete ? Swift.max(bought, purchase.quantity) : bought
      if isComplete { $0.purchasedAt = #bind(date) }
    }
    .execute(db)
  }

  static func setBought(_ id: ID, to quantity: Double, in db: Database) throws {
    try find(id).update {
      $0.purchasedQuantity = quantity
      $0.purchasedAt = #bind(nil)
    }
    .execute(db)
  }
}
