import Foundation
import Observation
import ScribelineStore

@MainActor
@Observable
final class ScanModel {
  static let checksOffKey = "shopping.checksOffByScanning"

  let projectID: Project.ID
  let checksOff: Bool
  private(set) var barcode: Barcode?
  private(set) var boughtBefore: Double?
  private(set) var checkOffs = 0
  var amount = 1.0
  private var purchaseID: Purchase.ID?
  private var checkedOffByScanning: Set<String> = []

  @ObservationIgnored @FetchAll var purchases: [Purchase]
  @ObservationIgnored @Dependency(\.defaultDatabase) private var database

  init(projectID: Project.ID, checksOff: Bool = UserDefaults.standard.bool(forKey: checksOffKey)) {
    self.projectID = projectID
    self.checksOff = checksOff
    _purchases = FetchAll(Purchase.where { $0.projectID.eq(projectID) })
  }

  var purchase: Purchase? { purchases.first { $0.id == purchaseID } }

  var open: [Purchase] { ShoppingList(purchases).shops.flatMap(\.purchases) }

  var matches: [Purchase] { purchases.filter { $0.barcode != nil && $0.barcode == barcode?.digits } }

  var next: Purchase? { matches.first { $0.remainingQuantity > 0 } }

  func scan(_ text: String) {
    guard let scanned = Barcode(text), scanned != barcode || purchase == nil else { return }
    barcode = scanned
    if let next {
      show(next)
      checkOffByScanning()
    } else {
      show(matches.first)
    }
  }

  private func checkOffByScanning() {
    guard checksOff, let barcode, checkedOffByScanning.insert(barcode.digits).inserted else { return }
    buy()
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
      checkOffByScanning()
    }
  }

  func buy() {
    guard let purchase else { return }
    withErrorReporting {
      try database.write { [amount] db in try Purchase.buy(amount, of: purchase.id, in: db) }
      boughtBefore = purchase.purchasedQuantity
      checkOffs += 1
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
