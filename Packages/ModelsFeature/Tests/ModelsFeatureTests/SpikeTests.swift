import Metal
import RealityKit
import Testing
import UIKit
@testable import ModelsFeature

@MainActor
@Suite(.serialized)
struct SpikeTests {
  @Test func pictures() async throws {
    guard let folder = ProcessInfo.processInfo.environment["GALLERY_DIR"].map({ URL(filePath: $0) }) else { return }
    var lines: [String] = []
    let wardrobe = try await WardrobeFiles.draft().finish().usdz
    let stl = try await ModelImportDraft(PickedModel.copy([BoxFiles.binarySTL(in: BoxFiles.folder())])).finish().usdz
    func dimmed(_ factor: Float) -> [(SIMD3<Float>, Float)] { ModelPicture.lights.map { ($0.0, $0.1 * factor) } }
    func draw(
      _ name: String, _ file: URL, lights: [(SIMD3<Float>, Float)] = ModelPicture.lights,
      format: MTLPixelFormat = .bgra8Unorm_srgb, frames: Int = 1, toneMapping: Bool? = nil
    ) async {
      do {
        let image = try await ModelPicture.draw(
          Entity(contentsOf: file), lights: lights, format: format, frames: frames, toneMapping: toneMapping)
        try image?.pngData()?.write(to: folder.appending(path: "spike-\(name).png"))
        lines.append("\(name): \(image == nil ? "nil" : "ok")")
      } catch {
        lines.append("\(name): \(error)")
      }
      try? lines.joined(separator: "\n").write(to: folder.appending(path: "spike.txt"), atomically: true, encoding: .utf8)
    }
    await draw("00-as-shipped", wardrobe)
    await draw("01-no-lights", wardrobe, lights: [])
    await draw("02-half", wardrobe, lights: dimmed(0.5))
    await draw("03-double", wardrobe, lights: dimmed(2))
    await draw("04-times-8", wardrobe, lights: dimmed(8))
    await draw("05-three-frames", wardrobe, frames: 3)
    await draw("06-linear-format", wardrobe, format: .bgra8Unorm)
    await draw("07-tone-mapping-on", wardrobe, toneMapping: true)
    await draw("08-tone-mapping-off", wardrobe, toneMapping: false)
    await draw("09-stl", stl)
  }
}
