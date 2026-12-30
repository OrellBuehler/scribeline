import CoreGraphics
import Foundation
import PaperKit

struct RenderedMarkup: Equatable, @unchecked Sendable {
  let image: CGImage
  let frame: CGRect

  static let maxPixel = 4096.0
  static let maxScale = 8.0

  @concurrent static func render(_ data: Data) async -> RenderedMarkup? {
    guard let markup = try? PaperMarkup(dataRepresentation: data) else { return nil }
    let frame = markup.contentsRenderFrame.intersection(markup.bounds)
    guard !frame.isEmpty else { return nil }
    let scale = min(maxPixel / max(frame.width, frame.height), maxScale)
    guard
      let context = CGContext(
        data: nil,
        width: Int((frame.width * scale).rounded(.up)),
        height: Int((frame.height * scale).rounded(.up)),
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
      )
    else { return nil }
    context.translateBy(x: 0, y: CGFloat(context.height))
    context.scaleBy(x: scale, y: -scale)
    context.translateBy(x: -frame.minX, y: -frame.minY)
    await markup.draw(
      in: context,
      frame: markup.bounds,
      options: RenderingOptions(darkUserInterfaceStyle: false, layoutRightToLeft: false)
    )
    return context.makeImage().map { RenderedMarkup(image: $0, frame: frame) }
  }
}
