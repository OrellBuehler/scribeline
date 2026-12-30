import Foundation
import ScribelineStore

public struct RoomPlanState: Hashable, Sendable {
  public let projectID: Project.ID
  public let roomID: Room.ID
  public private(set) var draft: RoomDraft
  public private(set) var measurements: [MeasuredLength]
  public private(set) var conflicts: [MeasurementPlacement: RoomEditError] = [:]
  private var estimateSource: MeasurementSource
  private var date: Date

  public init(
    projectID: Project.ID, roomID: Room.ID, draft: RoomDraft, isScanned: Bool, date: Date = Date()
  ) {
    self.projectID = projectID
    self.roomID = roomID
    self.draft = draft
    self.measurements = []
    self.estimateSource = isScanned ? .scan : .other
    self.date = date
    if let ceiling = draft.usualHeight {
      for i in draft.walls.indices where draft.walls[i].isLevel && abs(draft.walls[i].startHeight - ceiling) <= 50 {
        try? self.draft.setHeight(ceiling, of: i)
      }
      for wall in self.draft.walls where wall.isLevel && wall.startHeight != ceiling {
        measurements.append(estimate(.wallStartHeight(wall.id), wall.startHeight))
        measurements.append(estimate(.wallEndHeight(wall.id), wall.endHeight))
      }
    }
    for (i, wall) in draft.walls.enumerated() {
      guard let length = wall.confirmedLength else { continue }
      var row = estimate(.wallLength(wall.id), length)
      row.source = .tape
      row.label = PlanLabels.text(for: .wallLength(draft.walls[i].id), in: draft)
      measurements.append(row)
    }
    syncEstimates(from: draft, changedBy: nil)
    for wall in draft.walls where wall.isGuessed {
      guard let row = current(.wallLength(wall.id)), let i = measurements.firstIndex(of: row) else { continue }
      measurements[i].source = .other
    }
  }

  public init?(room: Room, measurements: [MeasuredLength], date: Date = Date()) {
    guard let shape = room.shape, let draft = RoomDraft(shape: shape) else { return nil }
    projectID = room.projectID
    roomID = room.id
    self.draft = draft
    self.measurements = measurements.filter { $0.roomID == room.id }
    estimateSource = room.scannedAt == nil ? .other : .scan
    self.date = date
    applyMeasurements()
    syncEstimates(from: draft, changedBy: nil, isLoading: true)
  }

  var planMeasurements: [MeasuredLength] {
    measurements.filter { $0.placement?.belongsToRoomPlan == true }
  }

  public func isSame(as other: RoomPlanState) -> Bool {
    let (mine, others) = (planMeasurements, other.planMeasurements)
    let rows = Dictionary(others.map { ($0.id, $0) }) { first, _ in first }
    return mine.count == others.count && draft.isClose(to: other.draft)
      && mine.allSatisfy { row in
        guard let same = rows[row.id] else { return false }
        return row.source == same.source && row.placement == same.placement && row.label == same.label
          && row.replacesID == same.replacesID
          && abs(row.length.millimeters - same.length.millimeters) <= (row.status == .confirmed ? 0 : 1)
      }
  }

  public func current(_ placement: MeasurementPlacement) -> MeasuredLength? {
    let replaced = Set(measurements.compactMap(\.replacesID))
    return measurements
      .filter { $0.placement == placement && !replaced.contains($0.id) }
      .max { ($0.status == .confirmed ? 1 : 0, $0.measuredAt) < ($1.status == .confirmed ? 1 : 0, $1.measuredAt) }
  }

  public func displayed(_ placement: MeasurementPlacement) -> MeasuredLength? {
    if let row = current(placement), conflicts[placement] == nil, row.status == .confirmed || follows(row) { return row }
    return value(of: placement).map { estimate(placement, $0) }
  }

  public func value(of placement: MeasurementPlacement) -> Double? {
    guard placement == .ceilingHeight else { return draft.value(of: placement) }
    let heights = draft.walls.filter(usesCeilingHeight).map(\.startHeight).sorted()
    return heights.isEmpty ? nil : heights[heights.count / 2]
  }

  private func follows(_ row: MeasuredLength) -> Bool {
    row.status == .estimated && row.replacesID == nil && [.scan, .other].contains(row.source)
  }

  public func isConfirmed(_ placement: MeasurementPlacement) -> Bool {
    current(placement)?.status == .confirmed && conflicts[placement] == nil
  }

  public var placements: [MeasurementPlacement] {
    var result: [MeasurementPlacement] = []
    if hasCeilingHeight { result.append(.ceilingHeight) }
    for wall in draft.walls {
      result.append(.wallLength(wall.id))
      if !usesCeilingHeight(wall) { result += [.wallStartHeight(wall.id), .wallEndHeight(wall.id)] }
      result += wall.openings.flatMap { [.openingWidth($0.id), .openingHeight($0.id)] }
    }
    return result
  }

  public var hasCeilingHeight: Bool { draft.walls.contains(where: usesCeilingHeight) }

  public func usesCeilingHeight(_ wall: WallDraft) -> Bool {
    wall.isLevel && current(.wallStartHeight(wall.id)) == nil && current(.wallEndHeight(wall.id)) == nil
  }

  public var nextToMeasure: MeasurementPlacement? {
    let main = placements.filter {
      switch $0 {
      case .wallLength, .ceilingHeight, .wallStartHeight, .wallEndHeight: true
      default: false
      }
    }
    return main.first { $0 != .ceilingHeight && !isConfirmed($0) } ?? main.first { !isConfirmed($0) }
  }

  public mutating func confirm(
    _ placement: MeasurementPlacement,
    _ length: Length,
    source: MeasurementSource,
    deviceName: String? = nil,
    measuringEdge: MeasuringEdge? = nil,
    at date: Date = Date()
  ) throws(RoomEditError) {
    var next = self
    next.date = date
    next.measurements.append(MeasuredLength(
      projectID: projectID,
      roomID: roomID,
      replacesID: current(placement)?.id,
      label: PlanLabels.text(for: placement, in: draft),
      length: length,
      source: source,
      deviceName: deviceName,
      measuringEdge: measuringEdge,
      placement: placement,
      measuredAt: date
    ))
    next.applyMeasurements()
    if let error = next.conflicts[placement] { throw error }
    next.syncEstimates(from: draft, changedBy: nil)
    self = next
  }

  public mutating func addMissingEstimates() {
    syncEstimates(from: draft, changedBy: nil)
  }

  public mutating func edit(
    at date: Date = Date(), _ change: (inout RoomDraft) throws(RoomEditError) -> Void
  ) throws(RoomEditError) {
    var next = self
    next.date = date
    try change(&next.draft)
    guard !next.draft.isTooBig else { throw .tooMany }
    next.draft.lowerOpenings()
    next.detachChangedMeasurements(from: draft)
    next.addOwnHeights(ofWallsMissingIn: self)
    next.applyMeasurements()
    next.syncEstimates(from: draft, changedBy: .other)
    self = next
  }

  private mutating func detachChangedMeasurements(from old: RoomDraft) {
    for placement in Set(measurements.compactMap(\.placement)) where placement != .ceilingHeight {
      guard let value = draft.value(of: placement) else { continue }
      let hasMoved = draft.anchor(of: placement) != old.anchor(of: placement)
      let hasChanged = isConfirmed(placement)
        && abs(value - (current(placement)?.length.millimeters ?? value)) > RoomDraft.tolerance
      guard hasMoved || hasChanged else { continue }
      for i in measurements.indices where measurements[i].placement == placement {
        let row = measurements[i]
        if row.status == .confirmed || (hasMoved && !follows(row)) { measurements[i].placement = nil }
      }
    }
  }

  private mutating func addOwnHeights(ofWallsMissingIn old: RoomPlanState) {
    let ceiling = old.value(of: .ceilingHeight)
    for wall in draft.walls where wall.isLevel && old.draft.index(of: wall.id) == nil {
      if let ceiling, abs(wall.startHeight - ceiling) < 0.05 { continue }
      measurements.append(estimate(.wallStartHeight(wall.id), wall.startHeight))
      measurements.append(estimate(.wallEndHeight(wall.id), wall.endHeight))
    }
  }

  private mutating func apply(
    _ placement: MeasurementPlacement, _ value: Double, tolerance: Double = 1e-6
  ) throws(RoomEditError) {
    guard value <= RoomDraft.greatestLength else { throw .tooLarge }
    switch placement {
    case .wallLength(let id):
      if let i = draft.index(of: id) { try draft.setLength(value, of: i, tolerance: tolerance) }
    case .ceilingHeight:
      var next = draft
      for i in draft.walls.indices where usesCeilingHeight(draft.walls[i]) {
        try next.setHeight(value, of: i)
      }
      draft = next
    case .wallStartHeight(let id):
      if let i = draft.index(of: id) { try draft.setHeight(value, at: .start, of: i) }
    case .wallEndHeight(let id):
      if let i = draft.index(of: id) { try draft.setHeight(value, at: .end, of: i) }
    case .openingOffset(let id): try set(id, .offset, value)
    case .openingWidth(let id): try set(id, .width, value)
    case .openingHeight(let id): try set(id, .height, value)
    case .openingSillHeight(let id): try set(id, .sill, value)
    case .roomLine, .pageLine, .unknown: break
    }
  }

  private mutating func set(
    _ id: Opening.ID, _ dimension: OpeningDraft.Dimension, _ value: Double
  ) throws(RoomEditError) {
    guard case (let wall, var opening)? = draft.opening(id) else { return }
    if dimension == .width, value != opening.width, !opening.confirmed.contains(.offset) {
      let center = opening.offset + opening.width / 2
      opening.offset = max(0, min(center - value / 2, draft.length(of: wall) - value))
    }
    opening[dimension] = value
    opening.confirmed.insert(dimension)
    try draft.put(opening, on: wall)
  }

  private func isDrawn(_ row: MeasuredLength) -> Bool {
    guard let value = row.placement.flatMap(value) else { return false }
    return abs(value - row.length.millimeters) <= RoomDraft.tolerance
  }

  private mutating func applyMeasurements() {
    conflicts = [:]
    for i in draft.walls.indices {
      draft.walls[i].confirmedLength = nil
      for j in draft.walls[i].openings.indices { draft.walls[i].openings[j].confirmed = [] }
    }
    let confirmed = Set(measurements.compactMap(\.placement))
      .compactMap(current)
      .filter { $0.status == .confirmed }
      .sorted { (isDrawn($0) ? 0 : 1, $0.measuredAt, $0.id.uuidString) < (isDrawn($1) ? 0 : 1, $1.measuredAt, $1.id.uuidString) }

    let lengths = confirmed.filter {
      guard case .wallLength = $0.placement else { return false }
      return (RoomDraft.minimumLength...RoomDraft.greatestLength).contains($0.length.millimeters)
    }
    var together = draft
    for row in lengths {
      if case .wallLength(let id)? = row.placement, let i = together.index(of: id) {
        together.walls[i].confirmedLength = row.length.millimeters
      }
    }
    let solvedTogether = (try? together.settle(tolerance: OutlineSolver.storedTolerance)) != nil
    if solvedTogether { draft = together }

    var waiting = confirmed.filter { !solvedTogether || !lengths.contains($0) }
    var failed = Int.max
    while !waiting.isEmpty, waiting.count < failed {
      failed = waiting.count
      waiting = waiting.filter { row in
        guard let placement = row.placement else { return false }
        do throws(RoomEditError) {
          try apply(placement, row.length.millimeters, tolerance: OutlineSolver.storedTolerance)
          conflicts[placement] = nil
          return false
        } catch {
          conflicts[placement] = error
          return true
        }
      }
    }
  }

  private mutating func syncEstimates(
    from old: RoomDraft, changedBy source: MeasurementSource?, isLoading: Bool = false
  ) {
    func isGone(_ row: MeasuredLength) -> Bool {
      guard let placement = row.placement else { return false }
      return switch placement {
      case .wallLength(let id), .wallStartHeight(let id), .wallEndHeight(let id): draft.index(of: id) == nil
      case .openingOffset(let id), .openingWidth(let id), .openingHeight(let id), .openingSillHeight(let id):
        draft.opening(id) == nil
      default: false
      }
    }
    let gone = Set(measurements.filter(isGone).map(\.id))
    let deleted = Dictionary(
      measurements.filter { $0.status == .estimated && gone.contains($0.id) }.map { ($0.id, $0) },
      uniquingKeysWith: { first, _ in first }
    )
    measurements.removeAll { deleted[$0.id] != nil }
    for i in measurements.indices {
      var seen: Set<MeasuredLength.ID> = []
      while let old = measurements[i].replacesID.flatMap({ deleted[$0] }) {
        measurements[i].replacesID = seen.insert(old.id).inserted ? old.replacesID : nil
      }
    }
    for i in measurements.indices where gone.contains(measurements[i].id) { measurements[i].placement = nil }
    for placement in placements {
      guard let value = value(of: placement) else { continue }
      guard let row = current(placement) else {
        guard !isLoading else { continue }
        measurements.append(estimate(placement, value, source: old.value(of: placement) == nil ? source : nil))
        continue
      }
      guard follows(row), let i = measurements.firstIndex(where: { $0.id == row.id }) else { continue }
      let length = Length(roundingMillimeters: value)
      guard abs(row.length.millimeters - length.millimeters) > (isLoading ? 0.25 : 0) else { continue }
      measurements[i].length = length
      measurements[i].measuredAt = date
      if let source { measurements[i].source = source }
    }
    for i in measurements.indices {
      guard let placement = measurements[i].placement, draft.value(of: placement) != nil,
        PlanLabels.isAutomatic(measurements[i].label, for: placement, in: old)
      else { continue }
      measurements[i].label = PlanLabels.text(for: placement, in: draft)
    }
  }

  private func estimate(
    _ placement: MeasurementPlacement, _ value: Double, source: MeasurementSource? = nil
  ) -> MeasuredLength {
    MeasuredLength(
      projectID: projectID,
      roomID: roomID,
      label: PlanLabels.text(for: placement, in: draft),
      length: Length(roundingMillimeters: value),
      source: source ?? estimateSource,
      placement: placement,
      measuredAt: date
    )
  }
}

extension RoomDraft {
  func isClose(to other: RoomDraft) -> Bool {
    func numbers(_ draft: RoomDraft) -> [Double] {
      draft.corners.flatMap { [$0.x, $0.y] } + draft.walls.flatMap { wall in
        [wall.startHeight, wall.endHeight] + wall.heightBreaks.flatMap { [$0.x, $0.y] }
          + wall.openings.flatMap { [$0.offset, $0.width, $0.height, $0.sill] }
      }
    }
    func names(_ draft: RoomDraft) -> [[AnyHashable]] {
      draft.walls.map { wall in [wall.id, wall.heightBreaks.count] + wall.openings.flatMap { [$0.id, $0.kind] as [AnyHashable] } }
    }
    return names(self) == names(other) && zip(numbers(self), numbers(other)).allSatisfy { abs($0 - $1) <= 1 }
  }

  public var usualHeight: Double? {
    let heights = walls.filter(\.isLevel).map(\.startHeight).sorted()
    return heights.isEmpty ? nil : heights[heights.count / 2]
  }

  func anchor(of placement: MeasurementPlacement) -> [UUID] {
    switch placement {
    case .wallLength(let id), .wallEndHeight(let id): index(of: id).map { [id, walls[next($0)].id] } ?? []
    case .openingOffset(let id): opening(id).map { [walls[$0.wall].id] } ?? []
    default: []
    }
  }

  public func value(of placement: MeasurementPlacement) -> Double? {
    func wall<T>(_ id: Wall.ID, _ value: (Int) -> T) -> T? { index(of: id).map(value) }
    return switch placement {
    case .ceilingHeight: usualHeight
    case .wallLength(let id): wall(id) { length(of: $0) }
    case .wallStartHeight(let id): wall(id) { walls[$0].startHeight }
    case .wallEndHeight(let id): wall(id) { walls[$0].endHeight }
    case .openingOffset(let id): opening(id)?.opening.offset
    case .openingWidth(let id): opening(id)?.opening.width
    case .openingHeight(let id): opening(id)?.opening.height
    case .openingSillHeight(let id): opening(id)?.opening.sill
    case .roomLine, .pageLine, .unknown: nil
    }
  }
}
