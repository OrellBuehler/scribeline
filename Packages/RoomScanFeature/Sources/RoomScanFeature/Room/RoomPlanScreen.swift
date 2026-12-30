import RoomPlanning
import ScribelineStore
import ScribelineUI
import SwiftUI

public struct RoomPlanScreen: View {
  private let roomID: Room.ID
  private let measure: (MeasuredLength) -> AnyView

  @FetchOne private var room: Room?
  @FetchAll private var measurements: [MeasuredLength]
  @Dependency(\.defaultDatabase) private var database
  @State private var model: RoomPlanModel?
  @State private var hasLoaded = false
  @State private var newPlan: NewPlan?

  public init(roomID: Room.ID, @ViewBuilder measure: @escaping (MeasuredLength) -> some View) {
    self.roomID = roomID
    self.measure = { AnyView(measure($0)) }
    _room = FetchOne(Room.find(roomID))
    _measurements = FetchAll(MeasuredLength.where { $0.roomID.eq(roomID) })
  }

  public var body: some View {
    Group {
      if let model, let room {
        RoomPlanView(model: model, room: room, measure: measure) { newPlan = $0 }
      } else if hasLoaded {
        EmptyRoom(room: room, measure: measure) { newPlan = $0 }
      } else {
        Color.canvas.ignoresSafeArea()
      }
    }
    .navigationTitle(room?.name ?? "")
    .navigationBarTitleDisplayMode(.inline)
    .onChange(of: Contents(room: room, measurements: measurements), initial: true) { reload() }
    .fullScreenCover(item: $newPlan) { kind in
      if let room {
        switch kind {
        case .scan: ScanRoomScreen(room: room) { newPlan = .drawing }
        case .drawing: DrawRoomScreen(room: room)
        }
      }
    }
  }

  private func reload() {
    withErrorReporting {
      let state = try database.write { try RoomPlanStore.refresh(roomID, in: $0) }
      if let state {
        if let model {
          model.reload(state)
        } else {
          model = RoomPlanModel(state) { [database] old, new in
            try database.write { try RoomPlanStore.save(new, replacing: old, in: $0) }
          }
        }
      } else {
        model = nil
      }
      hasLoaded = true
    }
  }
}

enum NewPlan: String, Identifiable {
  case scan, drawing

  var id: String { rawValue }
}

private struct Contents: Equatable {
  let room: Room?
  let measurements: [MeasuredLength]
}

private struct EmptyRoom: View {
  let room: Room?
  let measure: (MeasuredLength) -> AnyView
  let start: (NewPlan) -> Void

  var body: some View {
    ScrollView {
      VStack(spacing: Space.l) {
        ContentUnavailableView {
          Label { Text("No plan yet", bundle: .module) } icon: { Image(systemName: "square.dashed") }
        } description: {
          if RoomScan.isSupported {
            Text("Walk around the room with your phone, or draw it from your own measurements.", bundle: .module)
          } else {
            Text("Draw the room from your own measurements. Scanning needs an iPhone or iPad with LiDAR.", bundle: .module)
          }
        }
        if let room { RoomPhotos(room: room, measure: measure) }
      }
      .padding(Space.l)
    }
    .defaultScrollAnchor(.center, for: .alignment)
    .scrollBounceBehavior(.basedOnSize)
    .background(.canvas)
    .mainActionBar {
      if RoomScan.isSupported {
        Button { start(.scan) } label: { Text("Scan the room", bundle: .module) }
        Button { start(.drawing) } label: { Text("Draw it by hand", bundle: .module) }
          .buttonStyle(.sideAction)
      } else {
        Button { start(.drawing) } label: { Text("Draw the room", bundle: .module) }
      }
    }
  }
}

extension View {
  public func keepsRoomsInStep() -> some View {
    modifier(KeepRoomsInStep())
  }
}

private struct KeepRoomsInStep: ViewModifier {
  @FetchAll private var measurements: [MeasuredLength]
  @Dependency(\.defaultDatabase) private var database

  func body(content: Content) -> some View {
    content.task(id: measurements) {
      await withErrorReporting {
        try await database.write { try RoomPlanStore.applyNewMeasurements(in: $0) }
      }
    }
  }
}
