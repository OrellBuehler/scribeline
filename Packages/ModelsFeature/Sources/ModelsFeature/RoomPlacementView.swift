#if !targetEnvironment(simulator)
import ARKit
import RealityKit
import ScribelineUI
import SwiftUI

struct RoomPlacementView: View {
  let name: String
  let size: ModelSize
  let file: URL

  @Environment(\.dismiss) private var dismiss
  @State private var room = RoomScene()

  static var isSupported: Bool { ARWorldTrackingConfiguration.isSupported }

  var body: some View {
    Group {
      if let problem = room.problem {
        ContentUnavailableView {
          Label { problem.text } icon: { Image(systemName: "camera") }
        }
        .background(.canvas)
      } else {
        RoomCamera(room: room)
          .ignoresSafeArea()
          .accessibilityLabel(Text("Camera view of your room", bundle: .module))
          .safeAreaInset(edge: .bottom) { panel }
      }
    }
    .overlay(alignment: .topTrailing) {
      Button(role: .close) { dismiss() }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .controlSize(.large)
        .padding(Space.l)
    }
    .task { await room.load(file) }
  }

  private var panel: some View {
    VStack(spacing: Space.m) {
      VStack(spacing: Space.xs) {
        Text(verbatim: size.formatted)
          .font(.title2.weight(.semibold).monospacedDigit())
          .foregroundStyle(.ink)
        hint
          .font(.subheadline)
          .foregroundStyle(.inkSecondary)
      }
      .multilineTextAlignment(.center)
      .accessibilityElement(children: .combine)
      Button { room.placeInCenter() } label: {
        if room.isPlaced {
          Text("Move it here", bundle: .module)
        } else {
          Text("Place it here", bundle: .module)
        }
      }
      .buttonStyle(room.isPlaced ? .sideAction : .mainAction)
      .disabled(!room.isLoaded)
    }
    .padding(Space.l)
    .frame(maxWidth: .infinity)
    .glassEffect(in: .rect(cornerRadius: Radius.card))
    .padding(Space.l)
  }

  private var hint: Text {
    if room.isFloorMissing {
      Text("No floor found there yet. Move the iPhone slowly over the floor and try again.", bundle: .module)
    } else if room.isPlaced {
      Text("Drag to move it, twist with two fingers to turn it", bundle: .module)
    } else {
      Text("Point the camera at the floor where \(name) should stand", bundle: .module)
    }
  }
}

private struct RoomCamera: UIViewRepresentable {
  let room: RoomScene

  func makeUIView(context: Context) -> ARView {
    room.start()
    return room.view
  }

  func updateUIView(_ view: ARView, context: Context) {}

  static func dismantleUIView(_ view: ARView, coordinator: ()) {
    view.session.pause()
  }
}
#endif
