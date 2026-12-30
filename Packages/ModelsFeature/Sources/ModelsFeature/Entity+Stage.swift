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

extension PerspectiveCamera {
  func show(_ radius: Float, aspect: Float, from viewpoint: Viewpoint) {
    camera.fieldOfViewInDegrees = Viewpoint.fieldOfView
    look(at: .zero, from: viewpoint.eye(showing: radius, aspect: aspect), relativeTo: nil)
  }
}
