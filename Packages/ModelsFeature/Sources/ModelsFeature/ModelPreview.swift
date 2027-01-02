import RealityKit
import ScribelineStore
import ScribelineUI
import SwiftUI
import simd

struct ModelPreview: View {
  let entity: Entity
  let size: ModelSize?
  var upAxis = UpAxis.y

  @Environment(\.colorScheme) private var colorScheme
  @State private var stage = Entity()
  @State private var holder = Entity()
  @State private var dimensions = Entity()
  @State private var camera = PerspectiveCamera()
  @State private var radius: Float = 1
  @State private var aspect: Float = 1
  @State private var viewpoint = Viewpoint()
  @GestureState private var drag = CGSize.zero
  @GestureState private var magnification: CGFloat = 1

  var body: some View {
    let eye = viewpoint.turned(by: drag).zoomed(by: magnification).eye(showing: radius, aspect: aspect)
    RealityView { content in
      content.camera = .virtual
      holder.addChild(entity)
      stage.addChild(holder)
      content.add(stage)
      content.add(dimensions)
      camera.camera.fieldOfViewInDegrees = Viewpoint.fieldOfView
      content.add(camera)
      arrange()
    } update: { _ in
      camera.look(at: .zero, from: eye, relativeTo: nil)
    }
    .onChange(of: size) { arrange() }
    .onChange(of: upAxis) { arrange() }
    .onChange(of: colorScheme) { arrange() }
    .onGeometryChange(for: Float.self) {
      Float($0.size.width / max($0.size.height, 1))
    } action: {
      aspect = $0
    }
    .contentShape(.rect)
    .gesture(
      DragGesture(minimumDistance: 0)
        .updating($drag) { value, drag, _ in drag = value.translation }
        .onEnded { viewpoint = viewpoint.turned(by: $0.translation) }
        .simultaneously(
          with: MagnifyGesture()
            .updating($magnification) { value, magnification, _ in magnification = value.magnification }
            .onEnded { viewpoint = viewpoint.zoomed(by: $0.magnification) })
    )
    .accessibilityElement()
    .accessibilityLabel(Text("3D preview", bundle: .module))
  }

  private func arrange() {
    holder.orientation = upAxis.rotation
    dimensions.children.removeAll()
    guard let extents = stage.fit(holder) else { return }
    let half = extents / 2
    radius = simd_length(half) + (size == nil ? 0.05 : 0.25)
    guard let size else { return }
    let color = UIColor(.action).resolvedColor(with: UITraitCollection(userInterfaceStyle: colorScheme == .dark ? .dark : .light))
    let gap: Float = 0.08
    dimensions.addChild(DimensionEntity.make(
      size.width, from: [-half.x, -half.y, half.z + gap], to: [half.x, -half.y, half.z + gap],
      text: [0, -0.1, 0], color: color))
    dimensions.addChild(DimensionEntity.make(
      size.depth, from: [half.x + gap, -half.y, half.z], to: [half.x + gap, -half.y, -half.z],
      text: [0.1, -0.07, 0], color: color))
    dimensions.addChild(DimensionEntity.make(
      size.height, from: [-half.x - gap, -half.y, half.z], to: [-half.x - gap, half.y, half.z],
      label: [-0.12, 0, 0.12], color: color))
  }
}

@MainActor
private enum DimensionEntity {
  static func make(
    _ length: Length, from start: SIMD3<Float>, to end: SIMD3<Float>,
    label labelOffset: SIMD3<Float> = .zero, text textOffset: SIMD3<Float> = .zero, color: UIColor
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
    text.position = textOffset - mesh.bounds.center
    let label = Entity()
    label.position = labelOffset
    label.components.set(BillboardComponent())
    label.addChild(text)
    entity.addChild(label)
    return entity
  }
}
