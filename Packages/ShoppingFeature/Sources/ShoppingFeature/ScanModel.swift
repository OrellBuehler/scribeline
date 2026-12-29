import Foundation
import Observation
import ScribelineStore

@MainActor
@Observable
final class ScanModel {
  let projectID: Project.ID
  private(set) var barcode: Barcode?
  private(set) var boughtBefore: Double?
  var amount = 1.0
  private var purchaseID: Purchase.ID?

  @ObservationIgnored @FetchAll var purchases: [Purchase]
  @ObservationIgnored @Dependency(\.defaultDatabase) private var database

  init(projectID: Project.ID) {
    self.projectID = projectID
    _purchases = FetchAll(Purchase.where { $0.projectID.eq(projectID) })
  }

  var purchase: Purchase? { purchases.first { $0.id == purchaseID } }

  var open: [Purchase] { ShoppingList(purchases).shops.flatMap(\.purchases) }

  func scan(_ text: String) {
    guard let scanned = Barcode(text) else { return }
    let matches = purchases.filter { $0.barcode == scanned.digits }
    let next = matches.first { $0.remainingQuantity > 0 }
    if scanned == barcode, let purchase, purchase.remainingQuantity > 0 || next == nil { return }
    barcode = scanned
    show(next ?? matches.first)
  }

  func show(_ purchase: Purchase?) {
    purchaseID = purchase?.id
    amount = purchase?.remainingQuantity ?? 1
    boughtBefore = nil
  }

  func link(to purchase: Purchase) {
    guard let barcode else { return }
    withErrorReporting {
      try database.write { db in
        try Purchase.find(purchase.id).update { $0.barcode = #bind(barcode.digits) }.execute(db)
      }
      show(purchase)
    }
  }

  func buy() {
    guard let purchase else { return }
    withErrorReporting {
      try database.write { [amount] db in try Purchase.buy(amount, of: purchase.id, in: db) }
      boughtBefore = purchase.purchasedQuantity
    }
  }

  func undo() {
    guard let purchase, let boughtBefore else { return }
    withErrorReporting {
      try database.write { db in try Purchase.setBought(purchase.id, to: boughtBefore, in: db) }
      self.boughtBefore = nil
    }
  }
}
