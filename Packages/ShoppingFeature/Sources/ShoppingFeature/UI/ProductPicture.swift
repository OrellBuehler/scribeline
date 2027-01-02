#if os(iOS)
import Diagnostics
import ImageIO
import ScribelineStore
import ScribelineUI
import SwiftUI
import UniformTypeIdentifiers

struct ProductPicture: View {
  let fileID: StoredFile.ID

  @Dependency(\.defaultDatabase) private var database
  @State private var image: UIImage?

  var body: some View {
    RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
      .fill(.white)
      .overlay {
        if let image {
          Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .padding(Space.xs)
        }
      }
      .clipShape(.rect(cornerRadius: Radius.control, style: .continuous))
      .accessibilityHidden(true)
      .task(id: fileID) {
        guard let url = try? await database.fileURL(for: fileID) else { return }
        image = await UIImage(contentsOfFile: url.path(percentEncoded: false))?.byPreparingForDisplay()
      }
  }
}

func addPicture(from url: URL, to purchaseID: Purchase.ID, in database: any DatabaseWriter) async {
  guard
    let (data, _) = try? await URLSession.shared.data(from: url),
    let picture = smallPicture(data)
  else { return Log.shopping.warning("the picture of a product can't be loaded") }
  await withErrorReporting {
    try await database.write { db in
      guard let purchase = try Purchase.find(purchaseID).fetchOne(db) else { return }
      let file = try StoredFile.add(picture, name: "product.jpg", to: purchase.projectID, in: db)
      try Purchase.find(purchaseID).update { $0.imageFileID = #bind(file.id) }.execute(db)
    }
  }
}

func smallPicture(_ data: Data) -> Data? {
  let options: [CFString: Any] = [
    kCGImageSourceCreateThumbnailFromImageAlways: true,
    kCGImageSourceCreateThumbnailWithTransform: true,
    kCGImageSourceThumbnailMaxPixelSize: 800,
  ]
  guard
    let source = CGImageSourceCreateWithData(data as CFData, nil),
    let image = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
  else { return nil }
  let size = CGSize(width: image.width, height: image.height)
  let format = UIGraphicsImageRendererFormat()
  format.scale = 1
  format.opaque = true
  return UIGraphicsImageRenderer(size: size, format: format).jpegData(withCompressionQuality: 0.8) { context in
    UIColor.white.setFill()
    context.fill(CGRect(origin: .zero, size: size))
    UIImage(cgImage: image).draw(in: CGRect(origin: .zero, size: size))
  }
}
#endif
