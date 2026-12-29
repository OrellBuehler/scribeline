import Foundation

extension Length {
  public init?(parsing text: String, defaultUnit: LengthUnit) {
    var number = text.lowercased().filter { !$0.isWhitespace && !"'’".contains($0) }
    var unit = defaultUnit
    if let suffix = [LengthUnit.millimeters, .centimeters, .meters].first(where: { number.hasSuffix($0.symbol) }) {
      unit = suffix
      number.removeLast(suffix.symbol.count)
    }
    if let decimal = number.lastIndex(where: { $0 == "." || $0 == "," }) {
      let whole = number[..<decimal].filter { $0 != "." && $0 != "," }
      let separators = number[..<decimal].filter { $0 == "." || $0 == "," }
      guard !separators.contains(number[decimal]) else { return nil }
      number = whole + "." + number[number.index(after: decimal)...]
    }
    guard
      number.contains(where: \.isNumber),
      number.allSatisfy({ ("0"..."9").contains($0) || $0 == "." }),
      let value = Double(number)
    else { return nil }
    self.init(checking: value, in: unit)
  }

  public func formatted(_ unit: LengthUnit = .millimeters, locale: Locale = .autoupdatingCurrent) -> String {
    let number = value(in: unit)
      .formatted(.number.precision(.fractionLength(unit.fractionDigits)).locale(locale))
    return "\(number)\u{00A0}\(unit.symbol)"
  }
}
