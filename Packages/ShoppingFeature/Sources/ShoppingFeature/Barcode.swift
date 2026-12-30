struct Barcode: Hashable, Sendable {
  let digits: String

  init?(_ text: String) {
    var digits = text.filter { !$0.isWhitespace && $0 != "-" }
    guard digits.allSatisfy({ ("0"..."9").contains($0) }) else { return nil }
    switch digits.count {
    case 8, 13: break
    case 12: digits = "0" + digits
    case 14: if digits.hasPrefix("0") { digits.removeFirst() }
    default: return nil
    }
    if digits.count == 13, digits.hasPrefix("00000") { digits.removeFirst(5) }
    let sum = digits.reversed().enumerated().reduce(0) { sum, digit in
      sum + digit.element.wholeNumberValue! * (digit.offset.isMultiple(of: 2) ? 1 : 3)
    }
    guard sum.isMultiple(of: 10), digits.contains(where: { $0 != "0" }) else { return nil }
    self.digits = digits
  }
}
