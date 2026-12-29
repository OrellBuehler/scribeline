import PDFKit
import UIKit
import UniformTypeIdentifiers

enum TestPlan {
  static let size = CGSize(width: 400, height: 300)

  static func pdf(pages: Int = 1, rotation: Int = 0, crop: CGRect? = nil, password: String? = nil) throws -> URL {
    let data = UIGraphicsPDFRenderer(bounds: CGRect(origin: .zero, size: size)).pdfData { context in
      for _ in 0..<pages {
        context.beginPage()
        draw()
      }
    }
    guard let document = PDFDocument(data: data), let page = document.page(at: 0) else {
      throw CocoaError(.fileReadCorruptFile)
    }
    page.rotation = rotation
    if let crop { page.setBounds(crop, for: .cropBox) }
    let options: [PDFDocumentWriteOption: Any] =
      password.map {
        [.userPasswordOption: $0, .ownerPasswordOption: $0]
      } ?? [:]
    guard let written = document.dataRepresentation(options: options) else {
      throw CocoaError(.fileWriteUnknown)
    }
    return try write(written, name: "plan.pdf")
  }

  static func photo(orientation: CGImagePropertyOrientation = .up) throws -> URL {
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
      UIColor.white.setFill()
      context.fill(CGRect(origin: .zero, size: size))
      draw()
    }
    let data = NSMutableData()
    guard let cgImage = image.cgImage,
      let destination = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)
    else { throw CocoaError(.fileWriteUnknown) }
    let properties = [kCGImagePropertyOrientation: orientation.rawValue] as CFDictionary
    CGImageDestinationAddImage(destination, cgImage, properties)
    guard CGImageDestinationFinalize(destination) else { throw CocoaError(.fileWriteUnknown) }
    return try write(data as Data, name: "plan.png")
  }

  static func write(_ data: Data, name: String) throws -> URL {
    let folder = URL.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let url = folder.appending(path: name)
    try data.write(to: url)
    return url
  }

  private static func draw() {
    UIColor.red.setFill()
    UIBezierPath(rect: CGRect(x: 0, y: 0, width: 60, height: 60)).fill()
  }
}

struct Pixels {
  enum Tone: Equatable {
    case red, white, clear, other
  }

  let width: Int
  let bytes: [UInt8]

  subscript(x: Int, y: Int) -> Tone {
    let start = (y * width + x) * 4
    let pixel = (bytes[start], bytes[start + 1], bytes[start + 2], bytes[start + 3])
    switch pixel {
    case (200..., ..<70, ..<70, 200...): return .red
    case (240..., 240..., 240..., 240...): return .white
    case (_, _, _, ..<10): return .clear
    default: return .other
    }
  }
}

extension CGImage {
  var pixels: Pixels {
    var bytes = [UInt8](repeating: 0, count: width * height * 4)
    bytes.withUnsafeMutableBytes { buffer in
      CGContext(
        data: buffer.baseAddress,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
      )?.draw(self, in: CGRect(x: 0, y: 0, width: width, height: height))
    }
    return Pixels(width: width, bytes: bytes)
  }
}
