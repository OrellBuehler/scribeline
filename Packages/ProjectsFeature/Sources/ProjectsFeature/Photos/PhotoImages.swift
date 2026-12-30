import ImageIO
import ScribelineStore
import UIKit
import UniformTypeIdentifiers

extension PreparedPhoto {
  static let maximumPixelSize = 2400

  static func prepare(_ imageData: Data) async -> PreparedPhoto? {
    guard
      let source = CGImageSourceCreateWithData(imageData as CFData, nil),
      let image = downsampled(source, maximumPixelSize: maximumPixelSize)
    else { return nil }
    let output = NSMutableData()
    guard
      let destination = CGImageDestinationCreateWithData(output as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil)
    else { return nil }
    CGImageDestinationAddImage(destination, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
    guard CGImageDestinationFinalize(destination) else { return nil }
    return PreparedPhoto(data: output as Data, takenAt: captureDate(source) ?? Date())
  }

  private static func captureDate(_ source: CGImageSource) -> Date? {
    let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any]
    let exif = properties?[kCGImagePropertyExifDictionary] as? [CFString: Any]
    guard let text = exif?[kCGImagePropertyExifDateTimeOriginal] as? String else { return nil }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy:MM:dd HH:mm:ss"
    return formatter.date(from: text)
  }
}

func storedImage(_ id: StoredFile.ID, maximumPixelSize: Int, in database: any DatabaseReader) async -> UIImage? {
  guard
    let url = try? await database.fileURL(for: id),
    let source = CGImageSourceCreateWithURL(url as CFURL, nil),
    let image = downsampled(source, maximumPixelSize: maximumPixelSize)
  else { return nil }
  return UIImage(cgImage: image)
}

private func downsampled(_ source: CGImageSource, maximumPixelSize: Int) -> CGImage? {
  let options: [CFString: Any] = [
    kCGImageSourceCreateThumbnailFromImageAlways: true,
    kCGImageSourceCreateThumbnailWithTransform: true,
    kCGImageSourceThumbnailMaxPixelSize: maximumPixelSize,
  ]
  return CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary)
}
