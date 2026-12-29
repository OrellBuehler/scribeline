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
  static func checkOff(_ id: ID, amount: Double? = nil, at date: Date = Date(), in db: Database) throws {
    guard let purchase = try find(id).fetchOne(db), purchase.remainingQuantity > 0 else { return }
    let bought = purchase.purchasedQuantity + (amount ?? purchase.remainingQuantity)
    let isComplete = bought >= purchase.quantity - 0.000_1
    try find(id).update {
      $0.purchasedQuantity = isComplete ? Swift.max(bought, purchase.quantity) : bought
      if isComplete { $0.purchasedAt = #bind(date) }
    }
    .execute(db)
  }

  static func putBack(_ id: ID, boughtBefore: Double = 0, in db: Database) throws {
    try find(id).update {
      $0.purchasedQuantity = boughtBefore
      $0.purchasedAt = #bind(nil)
    }
    .execute(db)
  }
}
