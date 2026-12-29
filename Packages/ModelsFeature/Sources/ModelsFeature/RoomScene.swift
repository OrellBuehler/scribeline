import ARKit
import Observation
import RealityKit
import SwiftUI

@MainActor @Observable
final class RoomScene: NSObject {
  enum Problem {
    case unreadable, noCamera, stopped

    var text: Text {
      switch self {
      case .unreadable: Text("This model couldn’t be opened.", bundle: .module)
      case .noCamera: Text("Allow camera access in Settings to see the model in your room.", bundle: .module)
      case .stopped: Text("The camera view stopped. Close it and try again.", bundle: .module)
      }
    }
  }

  private(set) var isLoaded = false
  private(set) var isPlaced = false
  private(set) var isFloorMissing = false
  private(set) var problem: Problem?

  @ObservationIgnored private(set) lazy var view = ARView(
    frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
  @ObservationIgnored private var model: ModelEntity?
  @ObservationIgnored private var anchor: AnchorEntity?

  func start() {
    let configuration = ARWorldTrackingConfiguration()
    configuration.planeDetection = .horizontal
    configuration.environmentTexturing = .automatic
    if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
      configuration.sceneReconstruction = .mesh
      view.environment.sceneUnderstanding.options.insert(.occlusion)
    }
    view.session.delegate = self
    view.session.run(configuration)

    let coaching = ARCoachingOverlayView(frame: view.bounds)
    coaching.session = view.session
    coaching.goal = .horizontalPlane
    coaching.autoresizingMask = [.flexibleWidth, .flexibleHeight]
    view.addSubview(coaching)
    view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tap)))
  }

  func load(_ file: URL) async {
    do {
      let content = try await Entity(contentsOf: file)
      let model = Self.standing(content)
      view.installGestures([.translation, .rotation], for: model)
      self.model = model
      isLoaded = true
    } catch {
      problem = .unreadable
    }
  }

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

  func placeInCenter() {
    place(at: CGPoint(x: view.bounds.midX, y: view.bounds.midY))
  }

  @objc private func tap(_ gesture: UITapGestureRecognizer) {
    let point = gesture.location(in: view)
    guard view.entity(at: point) == nil else { return }
    place(at: point)
  }

  private func place(at point: CGPoint) {
    guard let model else { return }
    guard let hit = view.raycast(from: point, allowing: .estimatedPlane, alignment: .horizontal).first else {
      isFloorMissing = true
      return
    }
    let anchor = AnchorEntity(raycastResult: hit)
    model.transform = .identity
    anchor.addChild(model)
    view.scene.addAnchor(anchor)
    if let old = self.anchor { view.scene.removeAnchor(old) }
    self.anchor = anchor

    let position = hit.worldTransform.columns.3
    let camera = view.cameraTransform.translation
    let angle = atan2(camera.x - position.x, camera.z - position.z)
    model.setOrientation(simd_quatf(angle: angle, axis: [0, 1, 0]), relativeTo: nil)
    isFloorMissing = false
    isPlaced = true
  }
}

extension RoomScene: ARSessionDelegate {
  nonisolated func session(_ session: ARSession, didFailWithError error: any Error) {
    let isDenied = (error as? ARError)?.code == .cameraUnauthorized
    Task { @MainActor in
      problem = isDenied ? .noCamera : .stopped
    }
  }
}
