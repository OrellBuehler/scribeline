import Foundation

extension Length {
  public init?(parsing text: String, defaultUnit: LengthUnit) {
    var number = text.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)[...]
    var unit = defaultUnit
    if let suffix = [LengthUnit.millimeters, .centimeters, .meters].first(where: { number.hasSuffix($0.symbol) }) {
      unit = suffix
      number = number.dropLast(suffix.symbol.count)
      while number.last?.isWhitespace == true { number.removeLast() }
    }

    let decimal = number.lastIndex { $0 == "." || $0 == "," }
    let whole = decimal.map { number[..<$0] } ?? number
    let fraction = decimal.map { number[number.index(after: $0)...] } ?? ""
    guard
      let digits = Self.removingGrouping(from: whole, except: decimal.map { number[$0] }),
      fraction.count <= unit.fractionDigits.upperBound,
      !(digits + fraction).isEmpty,
      (digits + fraction).allSatisfy(("0"..."9").contains),
      let value = Double("0\(digits).\(fraction)0")
    else { return nil }
    self.init(checking: value, in: unit)
  }

  private static func removingGrouping(from text: Substring, except decimal: Character?) -> String? {
    guard let separator = text.first(where: { !$0.isNumber }) else { return String(text) }
    let groups = text.split(separator: separator, omittingEmptySubsequences: false)
    guard
      separator.isWhitespace || "'’.,".contains(separator),
      separator != decimal,
      (1...3).contains(groups[0].count),
      groups.dropFirst().allSatisfy({ $0.count == 3 })
    else { return nil }
    return groups.joined()
  }

  public func formatted(_ unit: LengthUnit = .millimeters, locale: Locale = .autoupdatingCurrent) -> String {
    let number = value(in: unit).formatted(
      .number.precision(.fractionLength(unit.fractionDigits)).grouping(.never).locale(locale)
    )
    return "\(number)\u{00A0}\(unit.symbol)"
  }
}
