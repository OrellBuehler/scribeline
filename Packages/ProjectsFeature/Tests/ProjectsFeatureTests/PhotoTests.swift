import Testing
import UIKit
@testable import ProjectsFeature

struct PhotoTests {
  @Test func makesLargePhotosSmaller() async throws {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let image = UIGraphicsImageRenderer(size: CGSize(width: 4000, height: 3000), format: format).image { context in
      UIColor.brown.setFill()
      context.fill(CGRect(x: 0, y: 0, width: 4000, height: 3000))
    }
    let data = try #require(image.jpegData(compressionQuality: 0.9))
    let photo = try #require(await PreparedPhoto.prepare(data))
    let prepared = try #require(UIImage(data: photo.data))
    #expect(prepared.size == CGSize(width: 2400, height: 1800))
  }

  @Test func refusesDataThatIsNotAPhoto() async {
    #expect(await PreparedPhoto.prepare(Data("not a photo".utf8)) == nil)
  }
}
