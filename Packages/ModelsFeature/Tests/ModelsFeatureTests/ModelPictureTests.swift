import Foundation
import Testing
import UIKit
@testable import ModelsFeature

@MainActor
struct ModelPictureTests {
  @Test func drawsTheModelOnATransparentBackground() async throws {
    let file = try await WardrobeFiles.draft().finish().usdz
    let picture = try #require(try await ModelPicture.make(of: file)?.cgImage)
    let middle = try color(of: picture, atX: picture.width / 2, y: picture.height / 2)
    #expect(middle.alpha == 255)
    #expect(middle.brightness > 100)
    #expect(try color(of: picture, atX: 4, y: 4).alpha == 0)
    if let folder = ProcessInfo.processInfo.environment["GALLERY_DIR"] {
      try UIImage(cgImage: picture).pngData()?.write(to: URL(filePath: folder).appending(path: "picture.png"))
    }
  }

  private func color(of picture: CGImage, atX x: Int, y: Int) throws -> (brightness: Int, alpha: Int) {
    let bytes = try #require(picture.dataProvider?.data as Data?)
    let pixel = bytes[(y * picture.bytesPerRow + x * 4)...].prefix(4).map(Int.init)
    return (pixel.prefix(3).reduce(0, +) / 3, pixel[3])
  }
}
