import Foundation
import Observation
import ScribelineStore

@MainActor @Observable
public final class RoomPlanModel {
  public private(set) var state: RoomPlanState
  public var selection: PlanSelection?
  public private(set) var problem: RoomEditError?
  public private(set) var strongestTurn = 0.0
  private var past: [RoomPlanState] = []
  private var future: [RoomPlanState] = []
  private var dragStart: RoomPlanState?
  private var measuring: MeasurementPlacement?
  public private(set) var saveFailed = false
  @ObservationIgnored private let save: (_ old: RoomPlanState, _ new: RoomPlanState) throws -> Void

  public init(
    _ state: RoomPlanState, save: @escaping (_ old: RoomPlanState, _ new: RoomPlanState) throws -> Void
  ) {
    self.state = state
    self.save = save
  }

  public var draft: RoomDraft { state.draft }
  public var canUndo: Bool { !past.isEmpty }
  public var canRedo: Bool { !future.isEmpty }

  @discardableResult
  public func confirm(
    _ placement: MeasurementPlacement,
    _ length: Length,
    source: MeasurementSource,
    deviceName: String? = nil,
    measuringEdge: MeasuringEdge? = nil
  ) -> Bool {
    change { state throws(RoomEditError) in
      strongestTurn = try state.confirm(
        placement, length, source: source, deviceName: deviceName, measuringEdge: measuringEdge
      )
    }
  }

  @discardableResult
  public func edit(_ body: (inout RoomDraft) throws(RoomEditError) -> Void) -> Bool {
    change { state throws(RoomEditError) in try state.edit(body) }
  }

  public func storedRow(for placement: MeasurementPlacement) -> MeasuredLength? {
    measuring = placement
    if state.current(placement) == nil {
      let origin = state
      state.addMissingEstimates()
      store(from: origin)
    }
    return state.current(placement) ?? state.displayed(placement)
  }

  public func add(_ kind: OpeningKind, to wall: UUID) {
    guard let index = draft.index(of: wall) else { return }
    guard let opening = draft.newOpening(kind, on: index) else {
      problem = .openingsOverlap
      return
    }
    if edit({ draft throws(RoomEditError) in try draft.put(opening, on: index) }) {
      selection = .opening(opening.id)
    }
  }

  public func splitWall(_ wall: UUID) {
    guard let index = draft.index(of: wall) else { return }
    var corner: UUID?
    edit { draft throws(RoomEditError) in
      let new = try draft.split(wall: index, at: draft.middle(of: index))
      corner = draft.walls[new].id
    }
    if let corner { selection = .corner(corner) }
  }

  public func deleteSelection() {
    guard let selection else { return }
    edit { draft throws(RoomEditError) in
      switch selection {
      case .opening(let id): draft.remove(opening: id)
      case .corner(let id):
        if let index = draft.index(of: id) { try draft.remove(corner: index) }
      case .wall: break
      }
    }
  }

  public func drag(_ target: PlanSelection, from start: Vec2, to point: Vec2, tolerance: Double) {
    let origin = dragStart ?? state
    let moved: RoomDraft? =
      switch target {
      case .corner(let id):
        origin.draft.index(of: id).flatMap {
          origin.draft.moving(corner: $0, to: origin.draft.snapped(point, corner: $0, tolerance: tolerance))
        }
      case .wall(let id):
        origin.draft.index(of: id).flatMap {
          let distance = origin.draft.direction(of: $0).perpendicular.dot(point - start)
          return origin.draft.moving(wall: $0, by: (distance / 10).rounded() * 10)
        }
      case .opening(let id):
        origin.draft.sliding(opening: id, by: point - start)
      }
    guard let moved else { return }
    dragStart = origin
    var next = origin
    try? next.edit { $0 = moved }
    state = next
  }

  public func nudge(_ target: PlanSelection, by distance: Double) {
    let moved: RoomDraft? =
      switch target {
      case .wall(let id): draft.index(of: id).flatMap { draft.moving(wall: $0, by: -distance) }
      case .opening(let id):
        draft.opening(id).flatMap { draft.sliding(opening: id, by: draft.direction(of: $0.wall) * distance) }
      case .corner: nil
      }
    if let moved { edit { $0 = moved } }
  }

  public func endDrag() {
    guard let origin = dragStart else { return }
    dragStart = nil
    guard state != origin else { return }
    commit(from: origin)
  }

  public func cancelDrag() {
    guard let origin = dragStart else { return }
    dragStart = nil
    state = origin
  }

  public func undo() {
    guard let last = past.popLast() else { return }
    future.append(state)
    restore(last)
  }

  public func redo() {
    guard let next = future.popLast() else { return }
    past.append(state)
    restore(next)
  }

  public func clearProblem() {
    problem = nil
    strongestTurn = 0
  }

  public func reload(_ state: RoomPlanState) {
    guard dragStart == nil, !state.isSame(as: self.state) else { return }
    strongestTurn = state.draft.largestTurn(from: draft)
    past = onlyMeasured(in: state) ? past + [self.state] : []
    future = []
    self.state = state
    dropMissingSelection()
  }

  private func onlyMeasured(in new: RoomPlanState) -> Bool {
    let known = Set(state.measurements.map(\.id))
    let added = new.measurements.filter { !known.contains($0.id) }
    return !added.isEmpty && added.count == new.measurements.count - known.count
      && added.allSatisfy { $0.placement == measuring }
  }

  @discardableResult
  private func change(_ body: (inout RoomPlanState) throws(RoomEditError) -> Void) -> Bool {
    let origin = state
    var next = state
    problem = nil
    strongestTurn = 0
    do {
      try body(&next)
    } catch {
      problem = error
      return false
    }
    guard next != origin else { return true }
    state = next
    commit(from: origin)
    return true
  }

  private func commit(from origin: RoomPlanState) {
    past.append(origin)
    if past.count > 100 { past.removeFirst() }
    future = []
    dropMissingSelection()
    store(from: origin)
  }

  private func restore(_ state: RoomPlanState) {
    let origin = self.state
    self.state = state
    problem = nil
    strongestTurn = 0
    dropMissingSelection()
    store(from: origin)
  }

  private func store(from origin: RoomPlanState) {
    do {
      try save(origin, state)
      saveFailed = false
    } catch {
      saveFailed = true
    }
  }

  private func dropMissingSelection() {
    if let selection, !draft.contains(selection) { self.selection = nil }
  }
}

extension RoomDraft {
  func largestTurn(from old: RoomDraft) -> Double {
    walls.indices.compactMap { i in
      old.index(of: walls[i].id).map { abs(angleDifference(direction(of: i).angle, old.direction(of: $0).angle)) }
    }
    .max() ?? 0
  }

  func middle(of wall: Int) -> Double {
    let middle = length(of: wall) / 2
    let openings = walls[wall].openings
    let free = ([middle] + openings.flatMap { [$0.offset, $0.end] }).filter { spot in
      spot >= Self.minimumLength && length(of: wall) - spot >= Self.minimumLength
        && !openings.contains { $0.offset < spot && spot < $0.end }
    }
    return free.min { abs($0 - middle) < abs($1 - middle) } ?? middle
  }

  func sliding(opening id: UUID, by distance: Vec2) -> RoomDraft? {
    guard case (let wall, var opening)? = opening(id), !opening.confirmed.contains(.offset) else { return nil }
    let along = direction(of: wall).dot(distance)
    let offset = ((opening.offset + along) / 10).rounded() * 10
    opening.offset = min(max(offset, 0), length(of: wall) - opening.width)
    var result = self
    return (try? result.put(opening, on: wall)) != nil ? result : nil
  }
}
