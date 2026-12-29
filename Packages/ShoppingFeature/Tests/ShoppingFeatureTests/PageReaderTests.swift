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
          """) + "<main><h1>Glue &amp; more</h1>Hello</main>")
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

  @Test(arguments: [("https://shop.example/paint?color=2", ["2"], "20"), ("https://shop.example/paint", [], nil)])
  func picksTheOfferOfTheShownVariant(address: String, codes: [String], price: String?) async throws {
    let content = try await read(
      data(
        """
        {"@type":"Product","name":"Paint","offers":[
        {"url":"https://shop.example/paint?color=1","gtin13":"1","price":10},
        {"url":"https://shop.example/paint?color=2","gtin13":"2","price":20}]}
        """), at: address)
    #expect(content.name == "Paint")
    #expect(content.codes == codes)
    #expect(content.price == price)
  }

  @Test func ignoresOtherProducts() async throws {
    let related = data("{\"@type\":\"Product\",\"name\":\"Wood glue\",\"gtin\":\"1\"}")
    let main = data("{\"@type\":\"Product\",\"name\":\"Parquet glue\",\"gtin\":\"2\"}")
    let elsewhere = data("{\"@type\":\"Product\",\"name\":\"Tile glue\",\"gtin\":\"3\",\"url\":\"/tile-glue\"}")
    #expect(try await read(related + main + "<h1>Parquet glue</h1>").codes == ["2"])
    #expect(try await read(related + "<h1>Something</h1>").codes == [])
    #expect(try await read(elsewhere + "<h1>Tile glue remover</h1>").codes == [])
    #expect(try await !read(related + main + "<h1>All products</h1>").hasProduct)
    #expect(try await !read(elsewhere + "<h1>Parquet glue</h1>").hasProduct)
    #expect(try await read(elsewhere + "<h1>Tile glue</h1>").codes == ["3"])
  }

  @Test func usesOnlyClearCodes() async throws {
    func glue(_ name: String, _ code: String) -> String {
      data("{\"@type\":\"Product\",\"name\":\"\(name)\",\"offers\":{\"gtin13\":\"\(code)\",\"price\":5}}")
    }
    let page = try await read(glue("Wood glue", "1") + glue("Tile glue", "2") + "<h1>Wood glue and Tile glue</h1>")
    #expect(!page.hasProduct)
    #expect(page.codes == [])
    #expect(page.price == nil)

    let twice = try await read(glue("Wood glue", "1") + data("{\"@type\":\"Product\",\"name\":\"Wood glue\",\"brand\":\"B\"}"))
    #expect(twice.hasProduct == false)
    let named = try await read(
      data("{\"@type\":\"Product\",\"name\":\"Wood glue\",\"brand\":\"B\"}") + glue("Wood glue", "1") + "<h1>Wood glue</h1>")
    #expect(named.codes == ["1"])
    #expect(named.price == "5")
    #expect(named.brand == "B")
  }

  @Test(arguments: [
    #"{"@type":"Product","name":"Paint","url":"/paint","gtin13":"1","offers":[{"url":"/paint?color=1","gtin13":"1"},{"url":"/paint?color=2"}]}"#,
    #"{"@type":"Product","name":"Paint","url":"/paint","offers":[{"url":"/paint?color=1","gtin13":"1","price":10}]}"#,
    #"{"@type":"Product","name":"Paint","offers":[{"gtin13":"1"},{"sku":"b"}]}"#,
    #"{"@type":"ProductGroup","name":"Paint","hasVariant":[{"@type":"Product","gtin13":"1"},{"@type":"Product","sku":"b"}]}"#,
  ])
  func leavesOutTheCodeOfAnotherVariant(json: String) async throws {
    let content = try await read(data(json) + "<h1>Paint</h1>", at: "https://shop.example/paint?color=2")
    #expect(content.name == "Paint")
    #expect(content.codes == [])
    #expect(content.price == nil)
  }

  @Test func ignoresTrackingInAddresses() async throws {
    let json = #"{"@type":"Product","name":"Paint","brand":"Col","offers":{"url":"/paint?utm_source=feed","gtin13":"1","price":10}}"#
    let content = try await read(data(json) + "<h1>Col Paint</h1>", at: "https://shop.example/paint?utm_source=mail")
    #expect(content.codes == ["1"])
    #expect(content.price == "10")
  }

  @Test func leavesOutTheCodeOfAnAccessory() async throws {
    let battery = data(#"{"@type":"Product","name":"Battery","gtin":"1"}"#)
    let nameless = data(#"{"@type":"Product","gtin":"2"}"#)
    let drill = data(#"{"@type":"Product","name":"Drill X200","gtin":"3"}"#)
    #expect(try await read(battery + "<h1>Drill X200 with Battery</h1>").codes == [])
    #expect(try await read(nameless + drill + "<h1></h1><h1>Drill X200</h1>").codes == ["3"])
    #expect(try await read(drill + "<title>Drill X200 | Shop</title><h1>Drills</h1>").codes == ["3"])
  }

  @Test func readsMicrodata() async throws {
    let content = try await read(
      """
      <div itemscope itemtype="https://schema.org/Product"><h1 itemprop="name"> Screw </h1>
      <span itemprop="brand" itemscope itemtype="https://schema.org/Brand"><a itemprop="name" href="/screwco">Screwco</a></span>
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
