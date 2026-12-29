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

  public func isSame(as other: RoomPlanState) -> Bool {
    func keys(_ state: RoomPlanState) -> Set<[AnyHashable]> {
      Set(state.measurements.map { [$0.id, $0.length, $0.source, $0.placement, $0.label, $0.replacesID] })
    }
    return draft.shape == other.draft.shape && keys(self) == keys(other)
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

  @discardableResult
  public mutating func confirm(
    _ placement: MeasurementPlacement,
    _ length: Length,
    source: MeasurementSource,
    deviceName: String? = nil,
    measuringEdge: MeasuringEdge? = nil,
    at date: Date = Date()
  ) throws(RoomEditError) -> Double {
    var next = self
    next.date = date
    let turn = try next.apply(placement, length.millimeters)
    next.conflicts[placement] = nil
    next.measurements.append(MeasuredLength(
      projectID: projectID,
      roomID: roomID,
      replacesID: current(placement)?.id,
      label: PlanLabels.text(for: placement, in: next.draft),
      length: length,
      source: source,
      deviceName: deviceName,
      measuringEdge: measuringEdge,
      placement: placement,
      measuredAt: date
    ))
    next.syncEstimates(from: draft, changedBy: nil)
    self = next
    return turn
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
    next.draft.lowerOpenings()
    next.detachChangedConfirmations()
    next.addOwnHeights(ofWallsMissingIn: self)
    next.syncEstimates(from: draft, changedBy: .other)
    self = next
  }

  private mutating func detachChangedConfirmations() {
    for placement in Set(measurements.compactMap(\.placement)) where placement != .ceilingHeight {
      guard isConfirmed(placement), let row = current(placement), let value = draft.value(of: placement),
        abs(value - row.length.millimeters) > RoomDraft.tolerance
      else { continue }
      for i in measurements.indices
      where measurements[i].placement == placement && measurements[i].status == .confirmed {
        measurements[i].placement = nil
      }
      switch placement {
      case .openingOffset(let id): unmark(id, .offset)
      case .openingWidth(let id): unmark(id, .width)
      case .openingHeight(let id): unmark(id, .height)
      case .openingSillHeight(let id): unmark(id, .sill)
      default: break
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
  ) throws(RoomEditError) -> Double {
    switch placement {
    case .wallLength(let id):
      guard let i = draft.index(of: id) else { return 0 }
      return try draft.setLength(value, of: i, tolerance: tolerance).largestTurn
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
    return 0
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

  private mutating func unmark(_ id: Opening.ID, _ dimension: OpeningDraft.Dimension) {
    for i in draft.walls.indices {
      for j in draft.walls[i].openings.indices where draft.walls[i].openings[j].id == id {
        draft.walls[i].openings[j].confirmed.remove(dimension)
      }
    }
  }

  private mutating func applyMeasurements() {
    let confirmed = Set(measurements.compactMap(\.placement))
      .compactMap(current)
      .filter { $0.status == .confirmed }
      .sorted { ($0.measuredAt, $0.id.uuidString) < ($1.measuredAt, $1.id.uuidString) }

    let lengths = confirmed.filter {
      if case .wallLength = $0.placement { true } else { false }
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
          _ = try apply(placement, row.length.millimeters, tolerance: OutlineSolver.storedTolerance)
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
      case .wallLength(let id):
        draft.index(of: id).map {
          row.status == .confirmed && draft.walls[$0].confirmedLength == nil && conflicts[placement] == nil
        } ?? true
      case .wallStartHeight(let id), .wallEndHeight(let id): draft.index(of: id) == nil
      case .openingOffset(let id): isStale(row, id, .offset)
      case .openingWidth(let id): isStale(row, id, .width)
      case .openingHeight(let id): isStale(row, id, .height)
      case .openingSillHeight(let id): isStale(row, id, .sill)
      default: false
      }
    }
    let gone = Set(measurements.filter(isGone).map(\.id))
    let deleted = Dictionary(
      uniqueKeysWithValues: measurements.filter { $0.status == .estimated && gone.contains($0.id) }.map { ($0.id, $0) }
    )
    measurements.removeAll { deleted[$0.id] != nil }
    for i in measurements.indices {
      while let old = measurements[i].replacesID.flatMap({ deleted[$0] }) { measurements[i].replacesID = old.replacesID }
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
      guard abs(row.length.rawValue - length.rawValue) > (isLoading ? 2 : 0) else { continue }
      measurements[i].length = length
      measurements[i].measuredAt = date
      if let source { measurements[i].source = source }
    }
    for i in measurements.indices {
      guard let placement = measurements[i].placement, draft.value(of: placement) != nil,
        measurements[i].label.isEmpty || measurements[i].label == PlanLabels.text(for: placement, in: old)
      else { continue }
      measurements[i].label = PlanLabels.text(for: placement, in: draft)
    }
  }

  private func isStale(_ row: MeasuredLength, _ id: Opening.ID, _ dimension: OpeningDraft.Dimension) -> Bool {
    guard let (_, opening) = draft.opening(id) else { return true }
    return row.status == .confirmed && !opening.confirmed.contains(dimension)
      && row.placement.map { conflicts[$0] == nil } ?? true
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
  public var usualHeight: Double? {
    let heights = walls.filter(\.isLevel).map(\.startHeight).sorted()
    return heights.isEmpty ? nil : heights[heights.count / 2]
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
