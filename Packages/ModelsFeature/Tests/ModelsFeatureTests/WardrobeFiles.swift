import Foundation
@testable import ModelsFeature

@MainActor
enum WardrobeFiles {
  static func draft() async throws -> ModelImportDraft {
    let folder = try BoxFiles.folder()
    let obj = folder.appending(path: "Wardrobe.obj")
    let mtl = folder.appending(path: "wardrobe.mtl")
    try wardrobe(depth: 600).write(to: obj, atomically: true, encoding: .utf8)
    try Self.mtl.write(to: mtl, atomically: true, encoding: .utf8)
    return try await ModelImportDraft(PickedModel.copy([obj, mtl]))
  }

  private static let mtl = "newmtl oak\nKd 0.72 0.53 0.35\nnewmtl white\nKd 0.93 0.93 0.91\nnewmtl dark\nKd 0.12 0.16 0.18\n"

  private static func wardrobe(depth: Float) -> String {
    var text = "mtllib wardrobe.mtl\n"
    var count = 0
    func box(_ material: String, _ low: SIMD3<Float>, _ high: SIMD3<Float>) {
      text += "o part\(count)\nusemtl \(material)\n"
      for z in [low.z, high.z] {
        for (x, y) in [(low.x, low.y), (high.x, low.y), (high.x, high.y), (low.x, high.y)] { text += "v \(x) \(y) \(z)\n" }
      }
      for face in [[1, 4, 3, 2], [5, 6, 7, 8], [1, 2, 6, 5], [2, 3, 7, 6], [3, 4, 8, 7], [4, 1, 5, 8]] {
        text += "f " + face.map { String($0 + count * 8) }.joined(separator: " ") + "\n"
      }
      count += 1
    }
    box("oak", [0, 80, 0], [1800, 2350, depth - 20])
    box("dark", [0, 0, 0], [1800, 80, depth - 60])
    for door in 0..<3 {
      let x = Float(door) * 600
      box("white", [x + 2, 82, depth - 20], [x + 598, 2348, depth])
      box("dark", [x + (door == 1 ? 40 : 540), 1100, depth], [x + (door == 1 ? 55 : 555), 1300, depth + 25])
    }
    return text
  }
}
