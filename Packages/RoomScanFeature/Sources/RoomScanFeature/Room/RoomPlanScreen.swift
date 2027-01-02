import Diagnostics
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
  @State private var isGone = false
  @State private var opened: OpenPlan?

  public init(roomID: Room.ID, @ViewBuilder measure: @escaping (MeasuredLength) -> some View) {
    self.roomID = roomID
    self.measure = { AnyView(measure($0)) }
    _room = FetchOne(Room.find(roomID))
    _measurements = FetchAll(MeasuredLength.where { $0.roomID.eq(roomID) })
  }

  public var body: some View {
    ZStack {
      if let model, let room {
        RoomPlanView(model: model, room: room, measure: measure) { open($0) }
      } else if isGone {
        MissingRoom()
      } else if hasLoaded {
        EmptyRoom(room: room, measure: measure) { open($0) }
      } else {
        Color.canvas.ignoresSafeArea()
      }
    }
    .navigationTitle(room?.name ?? "")
    .navigationBarTitleDisplayMode(.inline)
    .onChange(of: Contents(room: room, measurements: measurements), initial: true) { reload() }
    .fullScreenCover(item: $opened) { plan in
      switch plan.kind {
      case .scan: ScanRoomScreen(room: plan.room) { opened = OpenPlan(kind: .drawing, room: plan.room) }
      case .drawing: DrawRoomScreen(room: plan.room)
      }
    }
  }

  private func open(_ kind: NewPlan) {
    guard let room else { return Log.scan.error("the room to open is not in the database") }
    Log.scan.info("open \(kind)")
    opened = OpenPlan(kind: kind, room: room)
  }

  private func reload() {
    withErrorReporting {
      let (state, isGone) = try database.write { db in
        (try RoomPlanStore.refresh(roomID, in: db), try Room.find(roomID).fetchOne(db) == nil)
      }
      if isGone, !self.isGone { Log.scan.warning("the room on screen is not in the database") }
      self.isGone = isGone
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

enum NewPlan {
  case scan, drawing
}

private struct OpenPlan: Identifiable {
  let kind: NewPlan
  let room: Room

  var id: NewPlan { kind }
}

private struct Contents: Equatable {
  let room: Room?
  let measurements: [MeasuredLength]
}

private struct MissingRoom: View {
  var body: some View {
    ContentUnavailableView {
      Label { Text("This room is gone", bundle: .module) } icon: { Image(systemName: "square.slash") }
    } description: {
      Text("It was deleted here or on another device. Go back to add it again.", bundle: .module)
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(.canvas)
  }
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
