import RealityKit
import RoomPlanning
import SwiftUI

struct RoomSceneView: View {
  let draft: RoomDraft

  @Environment(\.self) private var environment
  @State private var camera = PerspectiveCamera()
  @State private var room = Entity()
  @State private var orbit = Orbit()
  @State private var dragStart: Orbit?
  @State private var pinchStart: Orbit?

  var body: some View {
    RealityView { content in
      content.camera = .virtual
      content.add(camera)
      content.add(room)
    }
    .contentShape(.rect)
    .gesture(turn.simultaneously(with: zoom))
    .onGeometryChange(for: Bool.self) { $0.size.width < $0.size.height } action: { isUpright in
      camera.camera = PerspectiveCameraComponent(near: 0.05, far: 500, fieldOfViewInDegrees: 45)
      camera.camera.fieldOfViewOrientation = isUpright ? .horizontal : .vertical
    }
    .onChange(of: look, initial: true) {
      room.children.removeAll()
      for part in RoomScene.entities(for: RoomMesh(draft), in: environment) { room.addChild(part) }
      placeCamera()
    }
    .onChange(of: orbit) { placeCamera() }
    .accessibilityElement()
    .accessibilityLabel(Text("3D view of the room", bundle: .module))
    .accessibilityAdjustableAction { direction in
      orbit.yaw += direction == .increment ? .pi / 4 : -.pi / 4
    }
  }

  private var look: [AnyHashable] {
    [draft, environment.colorScheme, environment.colorSchemeContrast]
  }

  private func placeCamera() {
    let size = RoomMesh(draft).size
    camera.look(at: orbit.target(in: size), from: orbit.position(around: size), relativeTo: nil)
  }

  private var turn: some Gesture {
    DragGesture(minimumDistance: 2)
      .onChanged { value in
        let start = dragStart ?? orbit
        dragStart = start
        orbit.turn(from: start, by: value.translation)
      }
      .onEnded { _ in dragStart = nil }
  }

  private var zoom: some Gesture {
    MagnifyGesture()
      .onChanged { value in
        let start = pinchStart ?? orbit
        pinchStart = start
        orbit.zoom(from: start, by: value.magnification)
      }
      .onEnded { _ in pinchStart = nil }
  }
}

struct Orbit: Equatable {
  var yaw: Float = .pi / 6
  var pitch: Float = .pi / 4
  var distance: Float = 1

  mutating func turn(from start: Orbit, by translation: CGSize) {
    yaw = start.yaw - Float(translation.width) * 0.008
    pitch = min(max(start.pitch + Float(translation.height) * 0.008, 0.1), .pi / 2 - 0.01)
  }

  mutating func zoom(from start: Orbit, by magnification: Double) {
    distance = min(max(start.distance / Float(max(magnification, 0.01)), 0.3), 2.5)
  }

  func target(in size: SIMD3<Float>) -> SIMD3<Float> { [0, size.y * 0.35, 0] }

  func position(around size: SIMD3<Float>) -> SIMD3<Float> {
    let reach = simd_length(size) * 1.5 * distance
    return target(in: size) + reach * SIMD3(cos(pitch) * sin(yaw), sin(pitch), cos(pitch) * cos(yaw))
  }
}

@MainActor
enum RoomScene {
  static func entities(for mesh: RoomMesh, in environment: EnvironmentValues) -> [Entity] {
    var background = material(.canvas, in: environment)
    background.faceCulling = .front
    let backdrop = ModelEntity(mesh: .generateSphere(radius: 200), materials: [background])
    let parts = mesh.parts.compactMap { part -> Entity? in
      guard let resource = try? MeshResource.generate(from: [descriptor(for: part)]) else { return nil }
      var material = material(color(of: part), in: environment)
      if part.surface == .window { material.blending = .transparent(opacity: 0.35) }
      return ModelEntity(mesh: resource, materials: [material])
    }
    return [backdrop] + parts
  }

  static func descriptor(for part: RoomMesh.Part) -> MeshDescriptor {
    var descriptor = MeshDescriptor()
    descriptor.positions = MeshBuffers.Positions(part.positions)
    descriptor.normals = MeshBuffers.Normals(part.normals)
    descriptor.primitives = .triangles(part.indices)
    return descriptor
  }

  private static func color(of part: RoomMesh.Part) -> Color {
    switch part.surface {
    case .floor: .sunken
    case .wall: .surface.mix(with: .mark, by: 0.1 + 0.25 * shade(part))
    case .cap: .action
    case .door: .mark
    case .window: .inkSecondary
    }
  }

  private static func shade(_ part: RoomMesh.Part) -> Double {
    guard let normal = part.normals.first else { return 0 }
    return Double(simd_dot(normal, simd_normalize(SIMD3<Float>(0.6, 0, 0.8))) + 1) / 2
  }

  private static func material(_ color: Color, in environment: EnvironmentValues) -> UnlitMaterial {
    UnlitMaterial(color: UIColor(cgColor: color.resolve(in: environment).cgColor), applyPostProcessToneMap: false)
  }
}
