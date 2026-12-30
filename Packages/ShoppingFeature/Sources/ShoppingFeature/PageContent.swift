import Foundation

struct PageContent: Decodable, Equatable, Sendable {
  var address: String
  var title: String?
  var siteName: String?
  var hasProduct = false
  var name: String?
  var brand: String?
  var description: String?
  var articleNumber: String?
  var codes: [String] = []
  var price: String?
  var currency: String?
  var image: String?
  var text: String?

  static let script: String = {
    let url = Bundle.module.url(forResource: "read-page", withExtension: "js")!
    return try! String(contentsOf: url, encoding: .utf8)
  }()
}
