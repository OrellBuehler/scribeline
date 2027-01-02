import Testing
import UIKit

@testable import RoomScanFeature

@Suite struct PhotoImageTests {
  @Test func photosAreStoredUprightAndSmall() throws {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let wide = UIGraphicsImageRenderer(size: CGSize(width: 4000, height: 3000), format: format).image { context in
      UIColor.red.setFill()
      context.fill(CGRect(x: 0, y: 0, width: 4000, height: 3000))
      UIColor.blue.setFill()
      context.fill(CGRect(x: 0, y: 0, width: 2000, height: 3000))
    }
    let turned = UIImage(cgImage: try #require(wide.cgImage), scale: 1, orientation: .right)
    let original = try #require(turned.jpegData(compressionQuality: 0.8))
    let data = try #require(PhotoImage.jpeg(from: original))
    let stored = try #require(PhotoImage.upright(data, maximumPixelSize: PhotoImage.maximumPixelSize))
    #expect(stored.width == 1800 && stored.height == 2400)
    #expect(UIImage(data: data)?.imageOrientation == .up)
    #expect(try color(of: stored, x: 900, y: 600) == [0, 0, 1])
    #expect(try color(of: stored, x: 900, y: 1800) == [1, 0, 0])
  }

  private func color(of image: CGImage, x: Int, y: Int) throws -> [Int] {
    let part = try #require(image.cropping(to: CGRect(x: x, y: y, width: 1, height: 1)))
    let context = try #require(CGContext(
      data: nil, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ))
    context.draw(part, in: CGRect(x: 0, y: 0, width: 1, height: 1))
    let pixel = try #require(context.data).assumingMemoryBound(to: UInt8.self)
    return (0..<3).map { pixel[$0] > 127 ? 1 : 0 }
  }
}
