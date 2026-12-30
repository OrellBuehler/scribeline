import Foundation
import Observation
import ScribelineStore

@MainActor
@Observable
final class FloorPlannerModel {
  struct Input: Hashable, Sendable {
    let shape: RoomShape
    let covering: FloorCovering
  }

  let roomID: Room.ID
  var draft = FloorCoveringDraft()
  private(set) var result: Result<FloorPlans, FloorPlanError>?
  private var saved: FloorCovering?

  @ObservationIgnored @FetchOne var room: Room?
  @ObservationIgnored @FetchAll var measurements: [MeasuredLength]
  @ObservationIgnored @FetchOne var stored: FloorCovering?
  @ObservationIgnored @FetchOne var purchase: Purchase?
  @ObservationIgnored @Dependency(\.defaultDatabase) private var database

  init(roomID: Room.ID) {
    self.roomID = roomID
    _room = FetchOne(Room.where { $0.id.eq(roomID) })
    _measurements = FetchAll(MeasuredLength.where { $0.roomID.eq(roomID) })
    _stored = FetchOne(FloorCovering.where { $0.roomID.eq(roomID) })
    _purchase = FetchOne(
      Purchase
        .join(FloorCovering.where { $0.roomID.eq(roomID) }) { $0.id.is($1.purchaseID) }
        .select { purchase, _ in purchase }
    )
    reload()
  }

  var status: MeasurementStatus {
    room?.shape?.outlineStatus(measurements: measurements) ?? .estimated
  }

  var input: Input? {
    guard let shape = room?.shape, let covering = draft.covering(for: roomID) else { return nil }
    return Input(shape: shape, covering: covering)
  }

  var plan: FloorPlan? { try? result?.get()[draft.direction] }

  func calculate() async {
    guard let input else {
      result = nil
      return
    }
    let result = await FloorPlans.calculate(shape: input.shape, covering: input.covering)
    if !Task.isCancelled { self.result = result }
  }

  func reload() {
    guard saved == nil || draft.covering(for: roomID) != nil else { return }
    withErrorReporting {
      guard let stored = try database.read({ db in try FloorCovering.find(roomID).fetchOne(db) }) else { return }
      let draft = FloorCoveringDraft(stored)
      guard draft != saved.map({ FloorCoveringDraft($0) }) else { return }
      self.draft = draft
      saved = draft.covering(for: roomID)
    }
  }

  func save() {
    guard let covering = draft.covering(for: roomID) else { return }
    guard covering != saved else { return reload() }
    withErrorReporting {
      try database.write { db in
        guard let stored = try FloorCovering.find(roomID).fetchOne(db) else {
          try FloorCovering.insert { covering }.execute(db)
          return
        }
        let saved = saved ?? stored
        try FloorCovering.find(roomID).update {
          if covering.name != saved.name { $0.name = covering.name }
          if covering.boardLength != saved.boardLength { $0.boardLength = covering.boardLength }
          if covering.boardWidth != saved.boardWidth { $0.boardWidth = covering.boardWidth }
          if covering.boardsPerPack != saved.boardsPerPack { $0.boardsPerPack = covering.boardsPerPack }
          if covering.direction != saved.direction { $0.direction = covering.direction }
          if covering.wallGap != saved.wallGap { $0.wallGap = covering.wallGap }
          if covering.minimumJointOffset != saved.minimumJointOffset {
            $0.minimumJointOffset = covering.minimumJointOffset
          }
          if covering.minimumPieceLength != saved.minimumPieceLength {
            $0.minimumPieceLength = covering.minimumPieceLength
          }
          if covering.minimumRowWidth != saved.minimumRowWidth { $0.minimumRowWidth = covering.minimumRowWidth }
          if covering.reservePercent != saved.reservePercent { $0.reservePercent = covering.reservePercent }
        }
        .execute(db)
      }
      saved = covering
    }
  }

  func addToShoppingList(name: String, unit: String) {
    guard let plan, let room, status == .confirmed else { return }
    save()
    withErrorReporting {
      try database.write { db in
        let linkedID = try FloorCovering.find(roomID).fetchOne(db)?.purchaseID
        if let linkedID, let linked = try Purchase.find(linkedID).fetchOne(db) {
          guard !linked.isPurchased else { return }
          try Purchase.find(linkedID).update {
            $0.name = name
            $0.quantity = Double(plan.packs)
            $0.unit = unit
          }
          .execute(db)
        } else {
          let purchase = Purchase(projectID: room.projectID, name: name, quantity: Double(plan.packs), unit: unit)
          try Purchase.insert { purchase }.execute(db)
          try FloorCovering.find(roomID).update { $0.purchaseID = #bind(purchase.id) }.execute(db)
        }
      }
    }
  }
}
