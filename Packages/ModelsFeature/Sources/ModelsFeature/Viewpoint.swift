import Foundation

struct Viewpoint: Equatable {
  static let fieldOfView: Float = 30

  var yaw: Float = 0.57
  var pitch: Float = 0.38
  var zoom: Float = 1

  func turned(by drag: CGSize) -> Viewpoint {
    var turned = self
    turned.yaw -= Float(drag.width) * 0.01
    turned.pitch = min(max(pitch + Float(drag.height) * 0.01, -1.4), 1.4)
    return turned
  }

  func zoomed(by magnification: CGFloat) -> Viewpoint {
    var zoomed = self
    zoomed.zoom = min(max(zoom * Float(magnification), 0.5), 5)
    return zoomed
  }

  func eye(showing radius: Float, aspect: Float) -> SIMD3<Float> {
    let half = Self.fieldOfView / 2 * .pi / 180
    let narrowest = min(half, atan(tan(half) * max(aspect, 0.1)))
    let distance = radius / sin(narrowest) / zoom
    return distance * SIMD3(sin(yaw) * cos(pitch), sin(pitch), cos(yaw) * cos(pitch))
  }
}
