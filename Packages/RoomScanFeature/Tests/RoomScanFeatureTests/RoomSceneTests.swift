import RealityKit
import RoomPlanning
import SwiftUI
import Testing

@testable import RoomScanFeature

@MainActor
@Suite struct RoomSceneTests {
  private let draft = RoomDraft.rectangle(width: 4000, depth: 3000, height: 2500)

  @Test func everyPartBecomesAMesh() throws {
    let mesh = RoomMesh(draft)
    for part in mesh.parts {
      #expect(throws: Never.self) { try MeshResource.generate(from: [RoomScene.descriptor(for: part)]) }
    }
    #expect(RoomScene.entities(for: mesh, in: EnvironmentValues()).count == mesh.parts.count + 1)
  }

  @Test func theCameraStaysAboveTheFloorAndOutsideTheRoom() {
    let size = RoomMesh(draft).size
    var orbit = Orbit()
    orbit.turn(from: orbit, by: CGSize(width: 90, height: -4000))
    #expect(orbit.position(around: size).y > 0)
    orbit.turn(from: orbit, by: CGSize(width: 0, height: 4000))
    #expect(orbit.pitch < .pi / 2)
    #expect(simd_length(Orbit().position(around: size)) > simd_length(size))
  }

  @Test func pinchingOutComesCloser() {
    var orbit = Orbit()
    orbit.zoom(from: orbit, by: 2)
    #expect(orbit.distance == 0.5)
    orbit.zoom(from: orbit, by: 100)
    #expect(orbit.distance == 0.3)
  }
}
