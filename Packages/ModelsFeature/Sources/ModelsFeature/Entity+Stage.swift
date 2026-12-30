import RealityKit
import simd

extension Entity {
  func fit(_ content: Entity) -> SIMD3<Float>? {
    let bounds = content.visualBounds(relativeTo: self)
    let largest = bounds.extents.max()
    guard largest > 0 else { return nil }
    scale = SIMD3(repeating: 1 / largest)
    position = -bounds.center / largest
    return bounds.extents / largest
  }
}
