import Foundation

enum BoxFiles {
  static let corners: [SIMD3<Float>] = [
    [0, 0, 0], [100, 0, 0], [100, 200, 0], [0, 200, 0],
    [0, 0, 300], [100, 0, 300], [100, 200, 300], [0, 200, 300]
  ]
  static let faces = [[0, 3, 2, 1], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]
  static let triangles = faces.flatMap { face in
    [[0, 1, 2], [0, 2, 3]].map { $0.map { corners[face[$0]] } }
  }

  static func folder() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
  }

  static func obj(in folder: URL) throws -> URL {
    var text = "mtllib box.mtl\no box\n"
    text += corners.map { "v \($0.x) \($0.y) \($0.z)\n" }.joined()
    for (material, group) in [("red", faces.prefix(3)), ("blue", faces.suffix(3))] {
      text += "usemtl \(material)\n"
      text += group.map { "f " + $0.map { String($0 + 1) }.joined(separator: " ") + "\n" }.joined()
    }
    let url = folder.appending(path: "box.obj")
    try text.write(to: url, atomically: true, encoding: .utf8)
    try "newmtl red\nKd 1 0 0\nnewmtl blue\nKd 0 0 1\n"
      .write(to: folder.appending(path: "box.mtl"), atomically: true, encoding: .utf8)
    return url
  }

  static func binarySTL(in folder: URL) throws -> URL {
    var data = Data(count: 80)
    append(UInt32(triangles.count), to: &data)
    for triangle in triangles {
      for vertex in [SIMD3<Float>.zero] + triangle {
        for value in [vertex.x, vertex.y, vertex.z] { append(value.bitPattern, to: &data) }
      }
      data.append(contentsOf: [0, 0])
    }
    let url = folder.appending(path: "binary.stl")
    try data.write(to: url)
    return url
  }

  static func asciiSTL(in folder: URL) throws -> URL {
    var text = "solid box\n"
    for triangle in triangles {
      text += "facet normal 0 0 0\nouter loop\n"
      text += triangle.map { "vertex \($0.x) \($0.y) \($0.z)\n" }.joined()
      text += "endloop\nendfacet\n"
    }
    let url = folder.appending(path: "ascii.stl")
    try (text + "endsolid box\n").write(to: url, atomically: true, encoding: .utf8)
    return url
  }

  private static func append(_ value: UInt32, to data: inout Data) {
    withUnsafeBytes(of: value.littleEndian) { data.append(contentsOf: $0) }
  }
}
