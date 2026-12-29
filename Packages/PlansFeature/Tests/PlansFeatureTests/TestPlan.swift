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

  static func floorPlan() throws -> URL {
    let bounds = CGRect(x: 0, y: 0, width: 842, height: 595)
    let data = UIGraphicsPDFRenderer(bounds: bounds).pdfData { context in
      context.beginPage()
      let cgContext = context.cgContext
      func line(_ width: CGFloat, _ points: [(CGFloat, CGFloat)]) {
        cgContext.setLineWidth(width)
        cgContext.addLines(between: points.map { CGPoint(x: $0.0, y: $0.1) })
        cgContext.strokePath()
      }
      func text(_ string: String, x: CGFloat, y: CGFloat, size: CGFloat = 12) {
        string.draw(at: CGPoint(x: x, y: y), withAttributes: [.font: UIFont.systemFont(ofSize: size)])
      }
      line(9, [(210, 415), (150, 415), (150, 120), (240, 120)])
      line(9, [(340, 120), (626, 120), (626, 415), (260, 415)])
      line(5, [(430, 120), (430, 210)])
      line(5, [(430, 260), (430, 415)])
      line(5, [(430, 300), (626, 300)])
      line(1, [(240, 117), (340, 117)])
      line(1, [(240, 123), (340, 123)])
      line(1, [(210, 415), (210, 465)])
      line(1, [(430, 210), (480, 210)])
      cgContext.addArc(center: CGPoint(x: 210, y: 415), radius: 50, startAngle: 0, endAngle: .pi / 2, clockwise: false)
      cgContext.strokePath()
      cgContext.addArc(center: CGPoint(x: 430, y: 210), radius: 50, startAngle: 0, endAngle: .pi / 2, clockwise: false)
      cgContext.strokePath()
      line(0.7, [(150, 85), (626, 85)])
      line(0.7, [(115, 120), (115, 415)])
      text("8.40", x: 376, y: 66)
      text("5.20", x: 84, y: 260)
      text("Living room", x: 240, y: 250)
      text("Kitchen", x: 510, y: 200)
      text("Bath", x: 515, y: 350)
      text("Ground floor, sample", x: 150, y: 500, size: 18)
    }
    return try write(data, name: "ground-floor.pdf")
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
