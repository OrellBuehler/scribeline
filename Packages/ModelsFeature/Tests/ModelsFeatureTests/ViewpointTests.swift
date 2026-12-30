import Foundation
import Testing
@testable import ModelsFeature

struct ViewpointTests {
  @Test(arguments: [0.4, 0.75, 1, 1.3, 2.5] as [Float], [0, 0.57, 1.6, 3.5] as [Float])
  func showsTheWholeModel(aspect: Float, yaw: Float) {
    for pitch in [-1.4, 0, 0.38, 1.4] as [Float] {
      let radius = Float(0.75).squareRoot()
      let eye = Viewpoint(yaw: yaw, pitch: pitch).eye(showing: radius, aspect: aspect)
      let distance = eye.length
      let forward = -eye / distance
      let right = SIMD3<Float>(cos(yaw), 0, -sin(yaw))
      let up = right.cross(forward)
      let limit = tan(Viewpoint.fieldOfView / 2 * .pi / 180)
      for x in [-0.5, 0.5] as [Float] {
        for y in [-0.5, 0.5] as [Float] {
          for z in [-0.5, 0.5] as [Float] {
            let offset = SIMD3(x, y, z) - eye
            let depth = offset.dot(forward)
            #expect(abs(offset.dot(up)) / depth <= limit)
            #expect(abs(offset.dot(right)) / depth <= limit * aspect)
          }
        }
      }
    }
  }

  @Test func followsTheFinger() {
    let start = Viewpoint()
    let right = start.turned(by: CGSize(width: 50, height: 0))
    #expect(right.yaw < start.yaw)
    #expect(right.pitch == start.pitch)
    #expect(start.turned(by: CGSize(width: 0, height: 50)).pitch > start.pitch)
    #expect(start.turned(by: CGSize(width: 0, height: 5000)).pitch == 1.4)
    #expect(start.turned(by: CGSize(width: 0, height: -5000)).pitch == -1.4)
  }

  @Test func zoomsWithinLimits() {
    let near = Viewpoint().zoomed(by: 2)
    #expect(near.eye(showing: 1, aspect: 1).length < Viewpoint().eye(showing: 1, aspect: 1).length)
    #expect(near.zoomed(by: 100).zoom == 5)
    #expect(near.zoomed(by: 0.001).zoom == 0.5)
  }
}
