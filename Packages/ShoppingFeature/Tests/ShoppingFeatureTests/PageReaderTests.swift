#if os(iOS)
import Foundation
import Testing
import WebKit

@testable import ShoppingFeature

@MainActor
struct PageReaderTests {
  private func read(_ html: String, at address: String = "https://shop.example/glue") async throws -> PageContent {
    let page = WebPage()
    for try await _ in page.load(html: html, baseURL: URL(string: address)!) {}
    return try #require(await page.content(includingText: true))
  }

  private func data(_ json: String) -> String { "<script type=\"application/ld+json\">\(json)</script>" }

  @Test func readsAGraphNextToBrokenData() async throws {
    let content = try await read(
      data("{broken")
        + data(
          """
          {"@graph":[{"@type":"WebPage"},{"@type":["Product","Thing"],"name":"Glue &amp; more","gtin":4006381333931,
          "brand":{"name":"Glueco"},"image":["/a.jpg"],"description":"<p>For parquet</p><p>9 kg</p>",
          "offers":{"@type":"AggregateOffer","lowPrice":5.5,"priceCurrency":"CHF"}}]}
          """) + "<main>Hello</main>")
    let product = try #require(Product(content))
    #expect(product.name == "Glue & more")
    #expect(product.brand == "Glueco")
    #expect(product.barcode?.digits == "4006381333931")
    #expect(product.details == "For parquet\n9 kg")
    #expect(product.priceInCents == 550)
    #expect(product.currency == "CHF")
    #expect(product.imageURL?.absoluteString == "https://shop.example/a.jpg")
    #expect(content.text?.contains("Hello") == true)
  }

  @Test(arguments: [("https://shop.example/paint?color=2", "Blue", ["2"]), ("https://shop.example/paint", "Paint", [])])
  func picksTheShownVariant(address: String, name: String, codes: [String]) async throws {
    let content = try await read(
      data(
        """
        {"@type":"ProductGroup","name":"Paint","hasVariant":[
        {"@type":"Product","name":"Red","gtin13":"1","offers":{"url":"https://shop.example/paint?color=1"}},
        {"@type":"Product","name":"Blue","gtin13":"2","offers":[{"url":"/paint?color=2"}]}]}
        """), at: address)
    #expect(content.name == name)
    #expect(content.codes == codes)
  }

  @Test func readsMicrodata() async throws {
    let content = try await read(
      """
      <div itemscope itemtype="https://schema.org/Product"><h1 itemprop="name"> Screw </h1>
      <span itemprop="brand" itemscope itemtype="https://schema.org/Brand"><b itemprop="name">Screwco</b></span>
      <meta itemprop="gtin13" content="4006381333931">
      <div itemprop="offers" itemscope itemtype="https://schema.org/Offer"><span itemprop="price">CHF 12.95</span></div>
      <div itemprop="isRelatedTo" itemscope itemtype="https://schema.org/Product"><b itemprop="name">Nail</b></div></div>
      """)
    let product = try #require(Product(content))
    #expect(product.name == "Screw")
    #expect(product.brand == "Screwco")
    #expect(product.barcode != nil)
    #expect(product.priceInCents == 1295)
  }

  @Test func usesTheTitleOfOtherPages() async throws {
    let content = try await read(
      "<title>All glue</title><meta property=\"og:site_name\" content=\"Shop\">"
        + data("{\"@type\":\"ItemList\",\"itemListElement\":[{\"@type\":\"Product\",\"name\":\"A\"}]}"))
    #expect(!content.hasProduct)
    #expect(Product(content)?.name == "All glue")
    #expect(Product(content)?.shop == "Shop")
  }
}
#endif
