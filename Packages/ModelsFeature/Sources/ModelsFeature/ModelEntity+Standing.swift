import RealityKit

extension ModelEntity {
  static func standing(_ content: Entity) -> ModelEntity {
    let bounds = content.visualBounds(relativeTo: nil)
    content.position -= [bounds.center.x, bounds.min.y, bounds.center.z]
    let model = ModelEntity()
    model.addChild(content)
    let box = ShapeResource.generateBox(size: bounds.extents)
      .offsetBy(translation: [0, bounds.extents.y / 2, 0])
    model.collision = CollisionComponent(shapes: [box])
    return model
  }
}
