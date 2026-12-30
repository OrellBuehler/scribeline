import Foundation

enum STLReader {
  static func read(_ url: URL) throws -> ModelGeometry {
    let data = try Data(contentsOf: url)
    var geometry = ModelGeometry()
    var part = ModelGeometry.Part(material: .init())
    var known: [SIMD3<Double>: Int32] = [:]

    func add(_ vertex: [Double?]) throws {
      let key = SIMD3(vertex.map { $0 ?? .nan })
      if known[key] == nil {
        known[key] = Int32(geometry.positions.count)
        try geometry.addPosition(vertex[...])
      }
      part.corners.append(.init(position: known[key]!))
    }

    if let triangles = binaryTriangles(in: data) {
      try data.withUnsafeBytes { bytes in
        for triangle in 0..<triangles {
          for vertex in 1...3 {
            let start = 84 + triangle * 50 + vertex * 12
            try add((0..<3).map {
              Double(Float(bitPattern: UInt32(littleEndian: bytes.loadUnaligned(fromByteOffset: start + $0 * 4, as: UInt32.self))))
            })
          }
        }
      }
    } else {
      for line in textLines(data) {
        let words = words(line)
        guard words.first?.lowercased() == "vertex", words.count > 3 else { continue }
        try add(words[1...3].map { Double($0) })
      }
      part.corners.removeLast(part.corners.count % 3)
    }
    geometry.parts = [part]
    return geometry
  }

  private static func binaryTriangles(in data: Data) -> Int? {
    guard data.count >= 84 else { return nil }
    let count = data.withUnsafeBytes { Int(UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: 80, as: UInt32.self))) }
    let size = 84 + count * 50
    let isText = data.prefix(1024).range(of: Data("facet".utf8)) != nil
    return size == data.count || (!isText && size < data.count) ? count : nil
  }
}
