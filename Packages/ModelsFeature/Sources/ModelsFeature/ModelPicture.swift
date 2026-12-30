import Metal
import RealityKit
import UIKit
import simd

@MainActor
enum ModelPicture {
  private static let cache = NSCache<NSURL, UIImage>()
  private static let pixels = 512

  static func make(of file: URL) async throws -> UIImage? {
    if let picture = cache.object(forKey: file as NSURL) { return picture }
    let model = try await Entity(contentsOf: file)
    guard let picture = try await draw(model) else { return nil }
    cache.setObject(picture, forKey: file as NSURL)
    return picture
  }

  static func draw(
    _ model: Entity, lights: [(SIMD3<Float>, Float)] = ModelPicture.lights, format: MTLPixelFormat = .bgra8Unorm_srgb, frames: Int = 1,
    toneMapping: Bool? = nil
  ) async throws -> UIImage? {
    let stage = Entity()
    stage.addChild(model)
    guard let extents = stage.fit(model) else { return nil }
    let camera = PerspectiveCamera()
    camera.camera.fieldOfViewInDegrees = Viewpoint.fieldOfView
    camera.look(at: .zero, from: Viewpoint().eye(showing: simd_length(extents) / 2 + 0.05, aspect: 1), relativeTo: nil)

    let renderer = try RealityRenderer()
    renderer.entities.append(stage)
    renderer.entities.append(camera)
    for (direction, intensity) in lights {
      let light = DirectionalLight()
      light.light.intensity = intensity
      light.look(at: .zero, from: direction, relativeTo: nil)
      renderer.entities.append(light)
    }
    renderer.activeCamera = camera
    renderer.cameraSettings.colorBackground = .color(CGColor(gray: 0, alpha: 0))
    renderer.cameraSettings.antialiasing = .multisample4X
    if let toneMapping { renderer.cameraSettings.isToneMappingEnabled = toneMapping }

    let descriptor = MTLTextureDescriptor.texture2DDescriptor(
      pixelFormat: format, width: pixels, height: pixels, mipmapped: false)
    descriptor.usage = [.renderTarget, .shaderRead]
    descriptor.storageMode = .shared
    guard let texture = MTLCreateSystemDefaultDevice()?.makeTexture(descriptor: descriptor) else { return nil }
    let output = try RealityRenderer.CameraOutput(.singleProjection(colorTexture: texture))
    for _ in 0..<frames {
    try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
      do {
        try renderer.updateAndRender(deltaTime: 0, cameraOutput: output, onComplete: { _ in continuation.resume() })
      } catch {
        continuation.resume(throwing: error)
      }
    }
    }
    return withExtendedLifetime(renderer) { picture(of: texture) }
  }

  static let lights: [(SIMD3<Float>, Float)] = [([1, 2, 3], 2500), ([-3, 1, 1], 1000), ([3, 0, -1], 1000)]

  private static func picture(of texture: any MTLTexture) -> UIImage? {
    let row = pixels * 4
    var bytes = Data(count: row * pixels)
    bytes.withUnsafeMutableBytes {
      texture.getBytes($0.baseAddress!, bytesPerRow: row, from: MTLRegionMake2D(0, 0, pixels, pixels), mipmapLevel: 0)
    }
    guard let provider = CGDataProvider(data: bytes as CFData) else { return nil }
    return CGImage(
      width: pixels, height: pixels, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: row,
      space: CGColorSpace(name: CGColorSpace.sRGB)!,
      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
      provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
    ).map { UIImage(cgImage: $0) }
  }
}
