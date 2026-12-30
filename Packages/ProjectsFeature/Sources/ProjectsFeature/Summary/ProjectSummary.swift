import ScribelineCore
import ScribelineUI
import SwiftUI

@MainActor
enum ProjectSummary {
  static let page = CGSize(width: 595.28, height: 841.89)
  static let margin: CGFloat = 48
  static let spacing: CGFloat = 14
  static let footerHeight: CGFloat = 28

  static func write(_ contents: ProjectContents.Value, images: [Photo.ID: UIImage]) throws -> URL {
    let folder = FileManager.default.temporaryDirectory.appending(path: "Summaries")
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let name = (contents.project?.name ?? localized("Project")).replacing("/", with: "-")
    let url = folder.appending(path: "\(name).pdf")
    try pdf(contents, images: images).write(to: url, options: .atomic)
    return url
  }

  static func pdf(_ contents: ProjectContents.Value, images: [Photo.ID: UIImage]) -> Data {
    let width = page.width - 2 * margin
    let blocks = SummaryBlock.blocks(for: contents, images: images).map { RenderedBlock($0, width: width) }
    let pageHeight = page.height - 2 * margin - footerHeight
    let pages = paginate(heights: blocks.map { min($0.height, pageHeight) }, pageHeight: pageHeight, spacing: spacing)

    let data = NSMutableData()
    var mediaBox = CGRect(origin: .zero, size: page)
    let info = [kCGPDFContextTitle: contents.project?.name ?? ""] as CFDictionary
    guard
      let consumer = CGDataConsumer(data: data as CFMutableData),
      let context = CGContext(consumer: consumer, mediaBox: &mediaBox, info)
    else { return Data() }

    for (number, indices) in pages.enumerated() {
      context.beginPDFPage(nil)
      var top = page.height - margin
      for index in indices {
        let block = blocks[index]
        let scale = min(1, pageHeight / block.height)
        top -= block.height * scale
        block.draw(in: context, at: CGPoint(x: margin, y: top), scale: scale)
        top -= spacing
      }
      RenderedBlock(
        SummaryFooter(name: contents.project?.name ?? "", page: number + 1, pageCount: pages.count),
        width: width
      )
      .draw(in: context, at: CGPoint(x: margin, y: margin))
      context.endPDFPage()
    }
    context.closePDF()
    return data as Data
  }
}

@MainActor
private struct RenderedBlock {
  let height: CGFloat
  private let renderer: ImageRenderer<AnyView>

  init(_ view: some View, width: CGFloat) {
    renderer = ImageRenderer(
      content: AnyView(
        view
          .frame(width: width, alignment: .leading)
          .environment(\.colorScheme, .light)
          .environment(\.dynamicTypeSize, .small)
      )
    )
    var height: CGFloat = 0
    renderer.render { size, _ in height = size.height }
    self.height = height
  }

  func draw(in context: CGContext, at origin: CGPoint, scale: CGFloat = 1) {
    context.saveGState()
    context.translateBy(x: origin.x, y: origin.y)
    context.scaleBy(x: scale, y: scale)
    renderer.render(rasterizationScale: 3) { _, draw in draw(context) }
    context.restoreGState()
  }
}
