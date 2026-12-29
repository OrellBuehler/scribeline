import Foundation
import ScribelineCore

enum Amount {
  static let units = ["", "packs", "m", "m²", "kg", "l"]

  static func parse(_ text: String) -> Double? {
    let number = text.withLatinDigits.trimmingCharacters(in: .whitespaces).replacing(",", with: ".")
    guard
      number.wholeMatch(of: /\d+(\.\d+)?/.asciiOnlyDigits()) != nil,
      let value = Double(number), value > 0, value <= 100_000
    else { return nil }
    return value
  }

  static func format(_ value: Double, locale: Locale = .autoupdatingCurrent) -> String {
    value.formatted(.number.precision(.fractionLength(0...3)).grouping(.never).locale(locale))
  }
}

extension String {
  var withLatinDigits: String {
    String(
      map { character in
        if character == "٫" { return "." }
        guard
          character.unicodeScalars.first?.properties.generalCategory == .decimalNumber,
          let value = character.wholeNumberValue
        else { return character }
        return Character("\(value)")
      })
  }
}

extension Purchase {
  var price: String? {
    guard let priceInCents else { return nil }
    let price = Decimal(priceInCents) / 100
    guard let currency else { return price.formatted(.number.precision(.fractionLength(2)).grouping(.never)) }
    return price.formatted(.currency(code: currency))
  }
}
