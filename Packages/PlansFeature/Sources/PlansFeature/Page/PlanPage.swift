import CoreGraphics
import ImageIO
import PDFKit
import PlanData

enum PlanFileError: Error, Hashable {
  case unreadable
  case passwordProtected
}

final class PlanPage: @unchecked Sendable {
  private enum Content {
    case pdf(PDFPage, PDFDocument)
    case image(CGImage)
  }

  static let imageCanvasSide = 2000.0

  let size: PlanSize
  private let content: Content
  private let lock = NSLock()

  private init(size: PlanSize, content: Content) {
    self.size = size
    self.content = content
  }

  @concurrent static func load(
    from url: URL,
    pageIndex: Int,
    imageMaxPixel: Int = 5000
  ) async throws -> PlanPage {
    if let document = PDFDocument(url: url) {
      guard !document.isLocked else { throw PlanFileError.passwordProtected }
      guard pageIndex < document.pageCount, let page = document.page(at: pageIndex) else {
        throw PlanFileError.unreadable
      }
      return try PlanPage(page: page, document: document)
    }
    return try PlanPage(imageAt: url, maxPixel: imageMaxPixel)
  }

  convenience init(page: PDFPage, document: PDFDocument) throws {
    let box = page.bounds(for: .cropBox)
    guard box.width > 0, box.height > 0 else { throw PlanFileError.unreadable }
    let isSideways = page.rotation % 180 != 0
    self.init(
      size: PlanSize(
        width: isSideways ? box.height : box.width,
        height: isSideways ? box.width : box.height
      ),
      content: .pdf(page, document)
    )
  }

  convenience init(imageAt url: URL, maxPixel: Int) throws {
    let options: [CFString: Any] = [
      kCGImageSourceCreateThumbnailFromImageAlways: true,
      kCGImageSourceCreateThumbnailWithTransform: true,
      kCGImageSourceShouldCacheImmediately: true,
      kCGImageSourceThumbnailMaxPixelSize: maxPixel,
    ]
    guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
      let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
    else { throw PlanFileError.unreadable }
    let scale = Self.imageCanvasSide / Double(max(image.width, image.height))
    self.init(
      size: PlanSize(width: Double(image.width) * scale, height: Double(image.height) * scale),
      content: .image(image)
    )
  }

  var bounds: CGRect {
    CGRect(x: 0, y: 0, width: size.width, height: size.height)
  }

  func draw(in context: CGContext) {
    context.saveGState()
    defer { context.restoreGState() }
    context.setFillColor(gray: 1, alpha: 1)
    context.fill(bounds)
    context.translateBy(x: 0, y: size.height)
    context.scaleBy(x: 1, y: -1)
    switch content {
    case .pdf(let page, _):
      lock.withLock { page.draw(with: .cropBox, to: context) }
    case .image(let image):
      context.interpolationQuality = .high
      context.draw(image, in: bounds)
    }
  }

  @concurrent func preview(maxPixel: Double) async -> CGImage? {
    let scale = maxPixel / max(size.width, size.height)
    guard
      let context = CGContext(
        data: nil,
        width: max(1, Int((size.width * scale).rounded())),
        height: max(1, Int((size.height * scale).rounded())),
        bitsPerComponent: 8,
        bytesPerRow: 0,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
      )
    else { return nil }
    context.translateBy(x: 0, y: CGFloat(context.height))
    context.scaleBy(x: CGFloat(context.width) / size.width, y: -CGFloat(context.height) / size.height)
    draw(in: context)
    return context.makeImage()
  }
}
