#if os(iOS)
import ScribelineStore
import ScribelineUI
import SwiftUI

extension Amount {
  static func unitName(_ unit: String, for quantity: Double) -> String {
    switch unit {
    case "": quantity == 1 ? String(localized: "piece", bundle: .module) : String(localized: "pieces", bundle: .module)
    case "pack", "packs": quantity == 1 ? String(localized: "pack", bundle: .module) : String(localized: "packs", bundle: .module)
    default: unit
    }
  }

  static func text(_ quantity: Double, _ unit: String) -> String {
    "\(format(quantity))\u{00A0}\(unitName(unit, for: quantity))"
  }
}

extension DimensionValue {
  init(_ quantity: Double, of unit: String) {
    self.init(Amount.format(quantity), unit: Amount.unitName(unit, for: quantity))
  }
}

struct PurchaseSummary: View {
  let purchase: Purchase

  var body: some View {
    HStack(alignment: .top, spacing: Space.l) {
      if let fileID = purchase.imageFileID {
        ProductPicture(fileID: fileID)
          .frame(width: 72, height: 72)
      }
      VStack(alignment: .leading, spacing: 2) {
        Text(purchase.name)
          .font(.title3.weight(.semibold))
          .foregroundStyle(.ink)
        if !purchase.brand.isEmpty {
          Text(purchase.brand)
            .foregroundStyle(.inkSecondary)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .accessibilityElement(children: .combine)
  }
}

struct PurchaseAmount: View {
  let purchase: Purchase

  var body: some View {
    VStack(alignment: .leading, spacing: Space.s) {
      if purchase.remainingQuantity > 0 {
        DimensionHero(
          String(localized: "To buy", bundle: .module), value: DimensionValue(purchase.remainingQuantity, of: purchase.unit))
        if purchase.purchasedQuantity > 0 {
          let bought = Amount.format(purchase.purchasedQuantity)
          Text("\(bought) of \(Amount.text(purchase.quantity, purchase.unit)) bought", bundle: .module)
            .font(.subheadline)
            .foregroundStyle(.inkSecondary)
        }
      } else {
        DimensionHero(
          String(localized: "Bought", bundle: .module),
          value: DimensionValue(max(purchase.purchasedQuantity, purchase.quantity), of: purchase.unit))
      }
    }
  }
}

struct PurchaseDetails: View {
  let purchase: Purchase

  var body: some View {
    if !purchase.details.isEmpty {
      Text(purchase.details)
        .foregroundStyle(.ink)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    VStack(spacing: Space.s) {
      if let price = purchase.price {
        row(Text("Price", bundle: .module), price)
      }
      if !purchase.articleNumber.isEmpty {
        row(Text("Article number", bundle: .module), purchase.articleNumber)
      }
      if let barcode = purchase.barcode {
        row(Text("Barcode", bundle: .module), barcode)
      }
    }
  }

  private func row(_ label: Text, _ value: String) -> some View {
    LabeledContent {
      Text(verbatim: value)
        .monospacedDigit()
        .foregroundStyle(.ink)
        .textSelection(.enabled)
    } label: {
      label.foregroundStyle(.inkSecondary)
    }
  }
}
#endif
