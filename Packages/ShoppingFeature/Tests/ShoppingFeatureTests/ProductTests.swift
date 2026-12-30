import Foundation
import Testing

@testable import ShoppingFeature

struct ProductTests {
  private func page(_ change: (inout PageContent) -> Void = { _ in }) -> PageContent {
    var page = PageContent(address: "https://www.shop.example/glue/1")
    change(&page)
    return page
  }

  @Test func readsProductData() throws {
    let json = """
      {"address":"https://www.shop.example/glue/1","title":"Glue | Shop","siteName":"Shop","hasProduct":true,
      "name":" Parquet  glue 9 kg","brand":"Glueco","description":"For parquet.\\n\\nCovers 8 m²","articleNumber":"2280261",
      "codes":["123","4009071035504"],"price":"66.99","currency":"eur","image":"/a.jpg?w=1"}
      """
    let content = try JSONDecoder().decode(PageContent.self, from: Data(json.utf8))
    #expect(
      Product(content)
        == Product(
          name: "Parquet glue 9 kg", brand: "Glueco", articleNumber: "2280261", details: "For parquet.\nCovers 8 m²",
          barcode: Barcode("4009071035504"), priceInCents: 6699, currency: "EUR", shop: "Shop",
          link: URL(string: "https://www.shop.example/glue/1"), imageURL: URL(string: "https://www.shop.example/a.jpg?w=1"),
          isFromProductData: true
        ))
  }

  @Test func readsPageWithoutProductData() throws {
    let page = page {
      $0.title = "Cordless screwdriver"
      $0.text = "Produktdetails | Artikelnummer: 1490372\nEAN(s): 4009071035504\nCHF 5"
      $0.image = "http://insecure.example/a.jpg"
    }
    let product = try #require(Product(page))
    #expect(product.name == "Cordless screwdriver")
    #expect(product.shop == "shop.example")
    #expect(product.articleNumber == "1490372")
    #expect(product.barcode?.digits == "4009071035504")
    #expect(product.imageURL == nil)
    #expect(product.priceInCents == nil)
  }

  @Test(arguments: [("12.495", 1250), ("4.125", 413), ("1299.00", 129_900), ("12", 1200), ("CHF 1'299.00", 129_900)])
  func pagePrices(text: String, cents: Int) {
    let page = page {
      $0.title = "Glue"
      $0.price = text
    }
    #expect(Product(page)?.priceInCents == cents)
  }

  @Test func refusesPagesWithoutName() {
    #expect(Product(page()) == nil)
    #expect(Product(PageContent(address: "about:blank", title: "Blank")) == nil)
  }

  @Test func ignoresSeveralBarcodesInTheText() {
    let page = page {
      $0.title = "Glue"
      $0.text = "EAN 4009071035504 and EAN 4006381333931"
    }
    #expect(Product(page)?.barcode == nil)
  }

  @Test(arguments: [
    (["4009071035504"], "4009071035504"), (["04009071035504", "4009071035504", "1"], "4009071035504"),
    (["4009071035504", "4006381333931"], nil), ([], nil),
  ])
  func usesOnlyAClearBarcode(codes: [String], digits: String?) {
    let page = page {
      $0.name = "Glue"
      $0.hasProduct = true
      $0.codes = codes
      $0.text = "EAN 96385074"
    }
    #expect(Product(page)?.barcode?.digits == digits)
  }

  @Test func shortensLongDescriptions() throws {
    let page = page {
      $0.title = "Glue"
      $0.description = String(repeating: "word ", count: 200)
    }
    let product = try #require(Product(page))
    #expect(product.details.count <= 401)
    #expect(product.details.hasSuffix("word…"))
  }

  @Test(arguments: [
    ("66.99", 6699), ("12,95", 1295), ("CHF 12.95", 1295), ("1'299.00", 129_900), ("1.299,50 €", 129_950),
    ("1,299", 129_900), ("5.5", 550), ("12.–", 1200), ("0.125", 13), ("40", 4000), ("1 299,00", 129_900), ("CHF 12.95 15.95", 1295), ("١٢٫٥", 1250), ("12,95¹", 1295),
    ("CHF 29.90¹", 2990),
  ])
  func prices(text: String, cents: Int) {
    #expect(Product.cents(text) == cents)
  }

  @Test(arguments: ["", "0", "0.00", "free", "99999999999999999999999"])
  func noPrices(text: String) {
    #expect(Product.cents(text) == nil)
  }

  @Test(arguments: [
    ("https://www.obi.de/p/1/glue?x=1#a", "https://www.obi.de/p/1/glue?x=1#a"),
    ("http://shop.example/a", "https://shop.example/a"),
    (" www.obi.de/p/1 ", "https://www.obi.de/p/1"),
    ("Look at this: https://shop.example/a", "https://shop.example/a"),
    ("HTTPS://shop.example", "https://shop.example"),
  ])
  func links(text: String, link: String) {
    #expect(URL(shopLink: text)?.absoluteString == link)
  }

  @Test(arguments: ["", "glue", "two words", "file:///etc/hosts", "javascript:alert(1)", "ftp://shop.example/a"])
  func noLinks(text: String) {
    #expect(URL(shopLink: text) == nil)
  }

  @Test func adoptsOnlyFactsFromThePage() {
    let text = "Glueco parquet glue, 9 kg bucket, covers 8 m². Buy now!"
    let product = Product(name: "Buy Glueco parquet glue online", details: "Long text")
    let refined = product.adopting(
      name: "Glueco Parquet Glue", brand: "Glueco", facts: ["9 kg bucket", "Covers 10 m²", " ", "For parquet"], from: text)
    #expect(refined.name == "Glueco Parquet Glue")
    #expect(refined.brand == "Glueco")
    #expect(refined.details == "9 kg bucket\nFor parquet")

    var known = product
    known.isFromProductData = true
    #expect(known.adopting(name: "Glueco", brand: "", facts: [], from: text) == known)

    let unchanged = product.adopting(name: "Wood glue", brand: "Other", facts: ["Covers 10 m²"], from: text)
    #expect(unchanged == product)
  }
}
