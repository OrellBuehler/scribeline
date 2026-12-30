import RealityKit
import ScribelineStore
import ScribelineUI
import SwiftUI

struct ModelPreview: View {
  let entity: Entity
  let size: ModelSize?
  var upAxis = UpAxis.y

  @Environment(\.colorScheme) private var colorScheme
  @State private var stage = Entity()
  @State private var holder = Entity()
  @State private var dimensions = Entity()

  var body: some View {
    RealityView { content in
      content.camera = .virtual
      let root = Entity()
      let camera = PerspectiveCamera()
      camera.look(at: .zero, from: [1.1, 0.8, 1.7], relativeTo: nil)
      holder.addChild(entity)
      stage.addChild(holder)
      root.addChild(stage)
      root.addChild(dimensions)
      content.add(root)
      content.add(camera)
      content.cameraTarget = root
      update()
    } update: { _ in
      update()
    }
    .realityViewCameraControls(.orbit)
    .accessibilityElement()
    .accessibilityLabel(Text("3D preview", bundle: .module))
  }

  private func update() {
    holder.orientation = upAxis.rotation
    let bounds = holder.visualBounds(relativeTo: stage)
    let largest = bounds.extents.max()
    guard largest > 0 else { return }
    stage.scale = SIMD3(repeating: 1 / largest)
    stage.position = -bounds.center / largest

    dimensions.children.removeAll()
    guard let size else { return }
    let color = UIColor(.action).resolvedColor(with: UITraitCollection(userInterfaceStyle: colorScheme == .dark ? .dark : .light))
    let half = bounds.extents / largest / 2
    let gap: Float = 0.08
    dimensions.addChild(DimensionEntity.make(
      size.width, from: [-half.x, -half.y, half.z + gap], to: [half.x, -half.y, half.z + gap],
      label: [0, -0.07, 0], color: color))
    dimensions.addChild(DimensionEntity.make(
      size.depth, from: [half.x + gap, -half.y, half.z], to: [half.x + gap, -half.y, -half.z],
      label: [0.1, -0.05, 0], color: color))
    dimensions.addChild(DimensionEntity.make(
      size.height, from: [-half.x - gap, -half.y, half.z], to: [-half.x - gap, half.y, half.z],
      label: [-0.12, 0, 0], color: color))
  }
}

@MainActor
private enum DimensionEntity {
  static func make(
    _ length: Length, from start: SIMD3<Float>, to end: SIMD3<Float>, label offset: SIMD3<Float>, color: UIColor
  ) -> Entity {
    let material = UnlitMaterial(color: color)
    let entity = Entity()
    entity.position = (start + end) / 2

    let thickness: Float = 0.005
    let direction = end - start
    entity.addChild(ModelEntity(mesh: .generateBox(size: simd_abs(direction) + thickness), materials: [material]))
    for corner in [-direction / 2, direction / 2] {
      let tick = ModelEntity(mesh: .generateBox(size: [0.05, thickness, thickness]), materials: [material])
      tick.position = corner
      tick.orientation = simd_quatf(angle: .pi / 4, axis: [0, 0, 1])
      entity.addChild(tick)
    }

    let mesh = MeshResource.generateText(
      ModelSize.millimeters(length), extrusionDepth: 0.0005, font: .systemFont(ofSize: 0.07, weight: .semibold))
    let text = ModelEntity(mesh: mesh, materials: [material])
    text.position = -mesh.bounds.center
    let label = Entity()
    label.position = offset
    label.components.set(BillboardComponent())
    label.addChild(text)
    entity.addChild(label)
    return entity
  }
}
