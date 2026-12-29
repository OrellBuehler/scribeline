import Foundation
import ScribelineStore

public struct RoomSketch: Hashable, Sendable {
  public enum Form: Hashable, CaseIterable, Sendable {
    case rectangle, lShape, free
  }

  public enum Field: Hashable, Sendable {
    case width, depth, cutWidth, cutDepth, height
  }

  public static let usualHeight = 2400.0

  public var form = Form.rectangle
  public var lengths: [Field: Length] = [:]
  public var isRough = false
  public var outline = DrawnOutline()
  public var isClosed = false

  public init() {}

  public var fields: [Field] {
    switch form {
    case .rectangle: [.width, .depth, .height]
    case .lShape: [.width, .depth, .cutWidth, .cutDepth, .height]
    case .free: [.height]
    }
  }

  public var draft: RoomDraft? {
    let height = value(.height) ?? Self.usualHeight
    guard height >= 1000 else { return nil }
    var draft: RoomDraft?
    switch form {
    case .rectangle:
      guard let width = value(.width), let depth = value(.depth) else { return nil }
      draft = .rectangle(width: width, depth: depth, height: height)
    case .lShape:
      guard let width = value(.width), let depth = value(.depth),
        let cutWidth = value(.cutWidth), let cutDepth = value(.cutDepth)
      else { return nil }
      draft = .lShape(width: width, depth: depth, cutWidth: cutWidth, cutDepth: cutDepth, height: height)
    case .free:
      draft = isClosed ? outline.room(height: height) : nil
    }
    if isRough {
      for i in draft?.walls.indices ?? 0..<0 { draft?.walls[i].confirmedLength = nil }
    }
    return draft
  }

  public func state(projectID: Project.ID, roomID: Room.ID, date: Date = Date()) -> RoomPlanState? {
    guard let draft else { return nil }
    var state = RoomPlanState(projectID: projectID, roomID: roomID, draft: draft, isScanned: false, date: date)
    if !isRough, let height = lengths[.height] {
      _ = try? state.confirm(.ceilingHeight, height, source: .tape, at: date)
    }
    return state
  }

  private func value(_ field: Field) -> Double? {
    lengths[field].map(\.millimeters).flatMap { $0 >= RoomDraft.minimumLength ? $0 : nil }
  }
}
