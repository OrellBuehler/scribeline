import Foundation

struct Product: Equatable, Sendable {
  var name: String
  var brand = ""
  var articleNumber = ""
  var details = ""
  var barcode: Barcode?
  var priceInCents: Int?
  var currency: String?
  var shop = ""
  var link: URL?
  var imageURL: URL?
  var isFromProductData = false
}

extension Product {
  init?(_ page: PageContent) {
    guard let link = URL(string: page.address), let host = link.host() else { return nil }
    let text = page.text ?? ""
    name = Self.clean(page.name) ?? Self.clean(page.title) ?? ""
    guard !name.isEmpty else { return nil }
    brand = Self.clean(page.brand) ?? ""
    articleNumber = Self.clean(page.articleNumber) ?? Self.articleNumber(in: text) ?? ""
    details = Self.shorten(page.description ?? "")
    let codes = Set(page.codes.compactMap(Barcode.init))
    barcode = codes.isEmpty && !page.hasProduct ? Self.barcode(in: text) : codes.count == 1 ? codes.first : nil
    priceInCents = page.price.flatMap { $0.wholeMatch(of: /\d+\.\d+/) == nil ? Self.cents($0) : Self.cents(of: Double($0)) }
    currency = priceInCents == nil ? nil : Self.currency(page.currency)
    shop = Self.clean(page.siteName).flatMap { $0.count <= 24 ? $0 : nil } ?? host.replacing(/^www\./, with: "")
    self.link = link
    imageURL = page.image.flatMap { URL(string: $0, relativeTo: link)?.absoluteURL }.flatMap { $0.scheme == "https" ? $0 : nil }
    isFromProductData = page.hasProduct
  }

  private static func clean(_ text: String?) -> String? {
    guard let text else { return nil }
    let words = text.split(whereSeparator: \.isWhitespace).joined(separator: " ")
    return words.isEmpty ? nil : words
  }

  private static func shorten(_ text: String) -> String {
    let lines = text.split(whereSeparator: \.isNewline).compactMap { clean(String($0)) }
    let whole = lines.joined(separator: "\n")
    guard whole.count > 400 else { return whole }
    let start = whole.prefix(400)
    return String(start[..<(start.lastIndex(where: \.isWhitespace) ?? start.endIndex)]) + "…"
  }

  private static func barcode(in text: String) -> Barcode? {
    let codes = Set(text.matches(of: /(?i)\b(?:EAN|GTIN)[^\d\n]{0,20}\n?\s*(\d{8,14})\b/).compactMap { Barcode(String($0.1)) })
    return codes.count == 1 ? codes.first : nil
  }

  private static func articleNumber(in text: String) -> String? {
    let match = text.firstMatch(
      of: /(?i)\b(?:Artikelnummer|Artikel-?\s?Nr\.?|Art\.?-?\s?Nr\.?|Article number|Item number|SKU)\s*:?\s*([A-Z\d][A-Z\d.\-\/]{2,19})/
    )
    return match.flatMap { $0.1.contains(where: \.isNumber) ? String($0.1) : nil }
  }

  private static func currency(_ text: String?) -> String? {
    guard let code = text?.trimmingCharacters(in: .whitespaces).uppercased(), code.count == 3 else { return nil }
    return code.allSatisfy { ("A"..."Z").contains($0) } ? code : nil
  }

  static func cents(_ text: String) -> Int? {
    let pattern = /\d{1,3}(?:[\s'’]\d{3})+(?:[.,]\d{1,2})?(?!\d)|\d[\d.,'’]*/.asciiOnlyDigits()
    guard let number = text.withLatinDigits.firstMatch(of: pattern)?.0 else { return nil }
    let digits = number.filter { $0.isNumber || $0 == "." || $0 == "," }
    var whole = digits[...]
    var fraction = ""[...]
    if let mark = digits.lastIndex(where: { $0 == "." || $0 == "," }) {
      let rest = digits[digits.index(after: mark)...]
      let marks = Set(digits.filter { !$0.isNumber })
      let isGrouping = rest.count == 3 && digits.first != "0" && marks.count == 1
      if !isGrouping {
        whole = digits[..<mark]
        fraction = rest
      }
    }
    return cents(of: Double("0\(whole.filter(\.isNumber)).\(fraction)0"))
  }

  private static func cents(of price: Double?) -> Int? {
    guard let price, (0.005..<10_000_000).contains(price) else { return nil }
    return Int((price * 100).rounded())
  }
}

extension URL {
  init?(shopLink text: String) {
    let words = text.split(whereSeparator: \.isWhitespace)
    guard
      let word = words.first(where: { $0.lowercased().hasPrefix("http") }) ?? (words.count == 1 ? words.first : nil),
      var parts = URLComponents(string: word.contains("://") ? String(word) : "https://\(word)"),
      ["http", "https"].contains(parts.scheme?.lowercased()),
      let host = parts.host, host.contains("."), !host.hasPrefix("."), !host.hasSuffix(".")
    else { return nil }
    parts.scheme = "https"
    guard let url = parts.url else { return nil }
    self = url
  }
}
