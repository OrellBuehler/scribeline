import RealityKit
import simd
import Testing
@testable import ModelsFeature

@MainActor
struct StandingTests {
  @Test func standsOnTheFloorAtRealSize() {
    let box = ModelEntity(mesh: .generateBox(size: [1.8, 2.4, 0.6]))
    box.position = [5, -3, 2]
    let content = Entity()
    content.addChild(box)

    let bounds = ModelEntity.standing(content).visualBounds(relativeTo: nil)
    #expect(simd_distance(bounds.extents, [1.8, 2.4, 0.6]) < 0.001)
    #expect(simd_distance(bounds.min, [-0.9, 0, -0.3]) < 0.001)
  }
}
