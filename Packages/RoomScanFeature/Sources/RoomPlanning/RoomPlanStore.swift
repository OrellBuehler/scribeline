import Foundation
import ScribelineStore

public struct ScanFiles: Hashable, Sendable {
  public var scan: Data
  public var model: Data?
  public var date: Date

  public init(scan: Data, model: Data?, date: Date = Date()) {
    self.scan = scan
    self.model = model
    self.date = date
  }
}

public enum RoomPlanStore {
  public static func load(_ roomID: Room.ID, in db: Database) throws -> RoomPlanState? {
    guard let room = try Room.find(roomID).fetchOne(db) else { return nil }
    return try load(room, in: db)
  }

  static func load(_ room: Room, in db: Database) throws -> RoomPlanState? {
    RoomPlanState(room: room, measurements: try MeasuredLength.where { $0.roomID.eq(room.id) }.fetchAll(db))
  }

  public static func save(_ new: RoomPlanState, replacing old: RoomPlanState, in db: Database) throws {
    try Room.find(new.roomID).update { $0.shape = #bind(new.draft.shape) }.execute(db)
    try saveMeasurements(new, replacing: old.measurements, in: db)
  }

  public static func create(_ state: RoomPlanState, for room: Room, scan: ScanFiles?, in db: Database) throws {
    if try Room.find(room.id).fetchOne(db) == nil { try Room.insert { room }.execute(db) }
    try create(state, scan: scan, in: db)
  }

  static func create(_ state: RoomPlanState, scan: ScanFiles?, in db: Database) throws {
    let old = try MeasuredLength.where { $0.roomID.eq(state.roomID) }.fetchAll(db)
    for row in old where row.placement?.belongsToRoomPlan == true {
      if row.status == .estimated {
        try MeasuredLength.find(row.id).delete().execute(db)
      } else {
        try MeasuredLength.find(row.id).update { $0.placement = #bind(nil) }.execute(db)
      }
    }
    let scanFile = try scan.map {
      try StoredFile.add($0.scan, name: "Room scan.json", to: state.projectID, in: db).id
    }
    let modelFile = try scan?.model.map {
      try StoredFile.add($0, name: "Room scan.usdz", to: state.projectID, in: db).id
    }
    try Room.find(state.roomID).update {
      $0.shape = #bind(state.draft.shape)
      $0.scanFileID = #bind(scanFile)
      $0.scanModelFileID = #bind(modelFile)
      $0.scannedAt = #bind(scan?.date)
    }
    .execute(db)
    try saveMeasurements(state, replacing: [], in: db)
  }

  public static func applyNewMeasurements(in db: Database) throws {
    for room in try Room.where({ $0.shape.isNot(nil) }).fetchAll(db) { _ = try refresh(room.id, in: db) }
  }

  public static func refresh(_ roomID: Room.ID, in db: Database) throws -> RoomPlanState? {
    guard let room = try Room.find(roomID).fetchOne(db), let state = try load(room, in: db) else { return nil }
    guard state.draft.shape != room.shape else { return state }
    let rows = try MeasuredLength.where { $0.roomID.eq(roomID) }.fetchAll(db)
    try Room.find(roomID).update { $0.shape = #bind(state.draft.shape) }.execute(db)
    try saveMeasurements(state, replacing: rows, in: db)
    return state
  }

  private static func saveMeasurements(
    _ state: RoomPlanState, replacing old: [MeasuredLength], in db: Database
  ) throws {
    let before = Dictionary(old.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    let kept = Set(state.measurements.map(\.id))
    for row in old where !kept.contains(row.id) && row.placement?.belongsToRoomPlan == true {
      try MeasuredLength.find(row.id).delete().execute(db)
    }
    for row in state.measurements {
      guard let previous = before[row.id] else {
        if row.placement?.belongsToRoomPlan == true { try MeasuredLength.insert { row }.execute(db) }
        continue
      }
      guard previous != row else { continue }
      try MeasuredLength.find(row.id).update {
        $0.length = #bind(row.length)
        $0.source = #bind(row.source)
        $0.label = #bind(row.label)
        $0.placement = #bind(row.placement)
        $0.replacesID = #bind(row.replacesID)
        $0.measuredAt = #bind(row.measuredAt)
      }
      .execute(db)
    }
  }
}

extension MeasurementPlacement {
  var belongsToRoomPlan: Bool {
    switch self {
    case .ceilingHeight, .wallLength, .wallStartHeight, .wallEndHeight,
      .openingOffset, .openingWidth, .openingHeight, .openingSillHeight, .roomLine:
      true
    case .pageLine, .unknown: false
    }
  }
}
