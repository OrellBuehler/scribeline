import PaperKit
import Testing
import UIKit

@testable import PlansFeature

struct RenderedMarkupTests {
  @Test func markupLandsWhereItWasDrawn() async throws {
    var markup = PaperMarkup(bounds: CGRect(x: 0, y: 0, width: 400, height: 300))
    let red = CGColor(srgbRed: 1, green: 0, blue: 0, alpha: 1)
    for frame in [CGRect(x: 20, y: 20, width: 60, height: 60), CGRect(x: 300, y: 20, width: 60, height: 60)] {
      markup.insertNewShape(
        configuration: ShapeConfiguration(type: .rectangle, fillColor: red, strokeColor: red, lineWidth: 1),
        frame: frame
      )
    }
    markup.insertNewShape(
      configuration: ShapeConfiguration(type: .rectangle, fillColor: red, strokeColor: red, lineWidth: 1),
      frame: CGRect(x: 20, y: 200, width: 60, height: 60)
    )
    let rendered = try #require(await RenderedMarkup.render(markup.dataRepresentation()))
    let pixels = rendered.image.pixels
    let scale = Double(rendered.image.width) / rendered.frame.width
    func tone(_ x: Double, _ y: Double) -> Pixels.Tone {
      pixels[Int((x - rendered.frame.minX) * scale), Int((y - rendered.frame.minY) * scale)]
    }
    #expect(tone(50, 50) == .red)
    #expect(tone(330, 50) == .red)
    #expect(tone(50, 230) == .red)
    #expect(tone(330, 230) == .clear)
  }

  @Test func emptyOrBrokenMarkupShowsNothing() async throws {
    let empty = PaperMarkup(bounds: CGRect(x: 0, y: 0, width: 400, height: 300))
    #expect(try await RenderedMarkup.render(empty.dataRepresentation()) == nil)
    #expect(await RenderedMarkup.render(Data("broken".utf8)) == nil)
  }
}
