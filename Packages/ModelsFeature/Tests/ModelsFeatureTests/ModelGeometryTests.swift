import Foundation
import Testing
@testable import ModelsFeature

struct ModelGeometryTests {
  let folder: URL

  init() throws {
    folder = try BoxFiles.folder()
  }

  private func file(_ name: String, _ text: String = "") throws -> URL {
    let url = folder.appending(path: name)
    try Data(text.utf8).write(to: url)
    return url
  }

  private func points(_ part: ModelGeometry.Part, in geometry: ModelGeometry) -> [SIMD3<Float>] {
    part.corners.map { geometry.positions[Int($0.position)] }
  }

  private func normals(in geometry: ModelGeometry) -> [SIMD3<Float>] {
    geometry.parts.flatMap(\.corners).map { geometry.normals[Int($0.normal)] }
  }

  private func area(_ points: [SIMD3<Float>]) -> Float {
    stride(from: 0, to: points.count, by: 3).reduce(0) {
      $0 + (points[$1 + 1] - points[$1]).cross(points[$1 + 2] - points[$1]).length / 2
    }
  }

  @Test(arguments: [BoxFiles.obj, BoxFiles.binarySTL, BoxFiles.asciiSTL] as [@Sendable (URL) throws -> URL])
  func readsABox(make: @Sendable (URL) throws -> URL) throws {
    let geometry = try ModelGeometry(contentsOf: make(folder))
    #expect(geometry.extents == [100, 200, 300])
    #expect(geometry.positions.count == 8)
    #expect(geometry.parts.flatMap(\.corners).count == 36)
    for (index, corner) in geometry.parts.flatMap(\.corners).enumerated() {
      let normal = geometry.normals[Int(corner.normal)]
      let point = geometry.positions[Int(corner.position)] - [50, 100, 150]
      #expect(normal.dot(normal) == 1 && (normal * normal).max() == 1, "corner \(index)")
      #expect(normal.dot(point) > 0)
    }
  }

  @Test func readsEveryWayToWriteAFace() throws {
    let obj = try file("faces.obj", """
      v 0 0 0 1 0.5 0
      v 1e0 0 0\r
      v 1 1 0
      v 0 1 0
      vt 0 0
      vt 1 0 0
      vn 0 0 1
      f 1 2 3 4
      f 1/1 2/2 3/1
      f 1//1 2//1 \\
        3//1
      f -4/-2/-1 -3/-1/-1 -2/9/7

      """)
    let geometry = try ModelGeometry(contentsOf: obj)
    let corners = try #require(geometry.parts.first).corners
    #expect(corners.count == 15)
    #expect(geometry.textures == [[0, 0], [1, 0]])
    #expect(corners[6...8].map(\.texture) == [0, 1, 0])
    #expect(corners[9...11].map(\.normal) == [0, 0, 0])
    #expect(corners[12...14].map(\.position) == [0, 1, 2])
    #expect(corners[12...14].map(\.texture) == [0, 1, -1])
    #expect(normals(in: geometry).allSatisfy { $0 == [0, 0, 1] })
  }

  @Test(arguments: [
    (4, [[0, 0], [3, 0], [3, 1], [1, 1], [1, 2], [0, 2]]),
    (5, [[2, 0], [2, 2], [3, 2], [3, 3], [0, 3], [0, 2], [1, 2], [1, 0]]),
    (6, [[0, 0], [3, 0], [3, 3], [2, 3], [2, 2], [1, 2], [1, 1], [0, 1]]),
    (15, [[0, 0], [4, 0], [4, 4], [0, 4], [0, 0], [1, 1], [1, 2], [2, 2], [2, 1], [1, 1]]),
  ] as [(Float, [SIMD2<Float>])])
  func fillsConcaveFacesOnlyInside(size: Float, outline: [SIMD2<Float>]) {
    for start in outline.indices {
      let shape = (outline[start...] + outline[..<start]).map { SIMD3($0, 0) }
      for shape in [shape, shape.reversed()] {
        #expect(area(OBJReader.triangulate(shape).map { shape[$0] }) == size)
      }
    }
  }

  @Test func fillsConcaveFacesOfTurnedWalls() {
    let wall: [SIMD3<Float>] = [
      [0.692820, 0, 0.4], [0.692820, 0.8, 0.4], [1.039230, 0.8, 0.6], [1.039230, 1.2, 0.6],
      [0, 1.2, 0], [0, 0.8, 0], [0.346410, 0.8, 0.2], [0.346410, 0, 0.2],
    ]
    for start in wall.indices {
      let shape = Array(wall[start...] + wall[..<start])
      #expect(abs(area(OBJReader.triangulate(shape).map { shape[$0] }) - 0.8) < 0.0001)
    }
  }

  @Test func smoothsCurvesAndKeepsEdges() throws {
    var text = "solid leg\n"
    let ring = (0..<24).map { SIMD3<Float>(cos(Float($0) * .pi / 12), sin(Float($0) * .pi / 12), 0) }
    func add(_ points: [SIMD3<Float>]) {
      text += "facet normal 0 0 0\nouter loop\n" + points.map { "vertex \($0.x) \($0.y) \($0.z)\n" }.joined() + "endloop\nendfacet\n"
    }
    let up: SIMD3<Float> = [0, 0, 5]
    for index in ring.indices {
      let (a, b) = (ring[index], ring[(index + 1) % 24])
      add([a, b, b + up])
      add([a, b + up, a + up])
      add([up, a + up, b + up])
    }
    let geometry = try ModelGeometry(contentsOf: file("leg.stl", text + "endsolid leg\n"))
    let corners = geometry.parts[0].corners
    for start in stride(from: 0, to: corners.count, by: 9) {
      for corner in corners[start..<start + 6] {
        let point = geometry.positions[Int(corner.position)] + ring[0]
        #expect(geometry.normals[Int(corner.normal)].dot([point.x, point.y, 0]) > 0.99)
      }
      #expect(corners[start + 6..<start + 9].allSatisfy { geometry.normals[Int($0.normal)] == [0, 0, 1] })
    }
    #expect(geometry.normals.count < 100)
  }

  @Test func keepsMillimetersFarFromTheOrigin() throws {
    let obj = try file("site.obj", "v 2600000.001 1200000 400\nv 2600000.002 1200000 400\nv 2600000.001 1200000.003 400\nf 1 2 3\n")
    let extents = try ModelGeometry(contentsOf: obj).extents
    #expect(abs(extents.x - 0.001) < 0.00001 && abs(extents.y - 0.003) < 0.00001)
  }

  @Test func findsTexturesWhereverTheMaterialFilePointsTo() throws {
    let mtl = try file("wardrobe.mtl", """
      newmtl Küche
      Kd 1 0.5 0
      map_Kd -s 1 1 1 -clamp on ./Textures/Wood/oak.png\r
      newmtl  handle
        map_Kd ..\\handle.jpg
      newmtl plinth
      map_Kd C:\\My Textures\\my oak.png
      d 0.5
      newmtl plain
      Kd 0.2 0.3 0.4
      bump unused.png

      """)
    let obj = try file("wardrobe.obj", """
      mtllib C:\\old\\Wardrobe.mtl
      v 0 0 0
      v 1 0 0
      v 0 1 0
      usemtl Küche
      f 1 2 3
      usemtl handle
      f 1 2 3
      usemtl plinth
      f 1 2 3
      usemtl plain
      f 1 2 3
      usemtl Küche
      f 3 2 1

      """)
    let images = try ["oak.PNG", "handle.jpg", "my oak.png"].map { try file($0) }
    let geometry = try ModelGeometry(contentsOf: obj, companions: [mtl] + images)
    #expect(!geometry.isMissingFiles)
    #expect(geometry.parts.map(\.material.image) == images + [nil])
    #expect(geometry.parts.map(\.corners.count) == [6, 3, 3, 3])
    #expect(geometry.parts[2].material.opacity == 0.5)
    #expect(geometry.parts[3].material.color == [0.2, 0.3, 0.4])
  }

  @Test func readsFilesFromWindows() throws {
    let mtl = folder.appending(path: "alt.mtl")
    try #require("newmtl Küche\r\nmap_Kd Küche.png\r\n".data(using: .isoLatin1)).write(to: mtl)
    let obj = folder.appending(path: "alt.obj")
    try (Data([0xEF, 0xBB, 0xBF]) + Data("v 0 0 0\r\nv 1 0 0\r\nv 0 1 0\r\nmtllib alt.mtl\r\nusemtl ".utf8)
      + #require("Küche\r\nf 1 2 3 # front\r\n".data(using: .isoLatin1))).write(to: obj)
    let image = try file("Küche.png")
    #expect(try ModelGeometry(contentsOf: obj, companions: [mtl, image]).parts.map(\.material.image) == [image])
  }

  @Test func readsBinarySTLThatStartsLikeText() throws {
    let url = try BoxFiles.binarySTL(in: folder)
    var data = Data("solid box".utf8) + Data(repeating: 0x20, count: 71)
    data += try Data(contentsOf: url).dropFirst(80) + Data(count: 7)
    try data.write(to: url)
    #expect(try ModelGeometry(contentsOf: url).extents == [100, 200, 300])
  }

  @Test func rejectsImpossibleNumbersInBinarySTL() throws {
    let url = try BoxFiles.binarySTL(in: folder)
    var data = try Data(contentsOf: url)
    for number in [Float(3e38), .infinity, .nan] {
      withUnsafeBytes(of: number.bitPattern.littleEndian) { data.replaceSubrange(108..<112, with: $0) }
      try data.write(to: url)
      #expect(throws: ModelImportError.unreadable) { try ModelGeometry(contentsOf: url) }
    }
  }

  @Test func noticesMissingMaterials() throws {
    let obj = try file("wardrobe.obj", "# exported\nmtllib wardrobe.mtl\nv 0 0 0\nv 1 0 0\nv 0 1 0\nf 1 2 3\n")
    let mtl = try file("wardrobe.mtl", "newmtl oak\nmap_Kd oak.png\n")
    #expect(try ModelGeometry(contentsOf: obj).isMissingFiles)
    #expect(try ModelGeometry(contentsOf: obj, companions: [mtl]).isMissingFiles)
    #expect(try !ModelGeometry(contentsOf: obj, companions: [mtl, file("oak.png")]).isMissingFiles)
  }

  @Test(arguments: ["", "not a model", "solid x\nvertex 1 2\nendsolid", "v 0 0 0\nf 1 2 3", "v 0 0 0\nv 0 0 0\nv 0 0 0\nf 1 2 3", "v 0 x 0",
    "v 0 0 0\nv 1e20 0 0\nv 0 1e20 0\nf 1 2 3", "v 0 0 0\nv 3e-12 0 0\nv 0 1e-11 0\nf 1 2 3", "v 0 0 0\nv 1e39 0 0\nv nan 0 0\nf 1 2 3"])
  func rejectsFilesWithoutAShape(text: String) throws {
    for name in ["empty.stl", "empty.obj"] {
      let file = try file(name, text)
      #expect(throws: ModelImportError.unreadable) { try ModelGeometry(contentsOf: file) }
    }
  }
}
