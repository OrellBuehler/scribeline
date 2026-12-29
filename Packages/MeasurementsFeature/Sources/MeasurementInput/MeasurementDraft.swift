import Foundation
import ScribelineStore

public struct MeasurementDraft: Identifiable, Equatable, Sendable {
  public var label: String
  public var note: String
  public var roomID: Room.ID?
  public var planID: Plan.ID?
  public var photoID: Photo.ID?
  public var entry: LengthEntry

  private var typedSource: MeasurementSource
  let base: MeasuredLength
  let original: MeasuredLength?
  public let replaced: MeasuredLength?

  public init(
    projectID: Project.ID,
    roomID: Room.ID? = nil,
    planID: Plan.ID? = nil,
    photoID: Photo.ID? = nil,
    label: String = "",
    unit: LengthUnit
  ) {
    self.init(
      MeasuredLength(
        projectID: projectID,
        roomID: roomID,
        planID: planID,
        photoID: photoID,
        label: label,
        length: .zero,
        source: .tape
      ),
      entry: LengthEntry(unit: unit)
    )
  }

  public init(editing measurement: MeasuredLength, unit: LengthUnit) {
    self.init(measurement, entry: LengthEntry(measurement.length, unit: unit), original: measurement)
  }

  public init(replacing measurement: MeasuredLength, unit: LengthUnit) {
    self.init(
      MeasuredLength(
        projectID: measurement.projectID,
        roomID: measurement.roomID,
        planID: measurement.planID,
        photoID: measurement.photoID,
        replacesID: measurement.id,
        label: measurement.label,
        length: .zero,
        source: .tape,
        placement: measurement.placement
      ),
      entry: LengthEntry(unit: unit),
      replaced: measurement
    )
  }

  private init(
    _ base: MeasuredLength,
    entry: LengthEntry,
    original: MeasuredLength? = nil,
    replaced: MeasuredLength? = nil
  ) {
    self.base = base
    self.original = original
    self.replaced = replaced
    self.entry = entry
    label = base.label
    note = base.note
    roomID = base.roomID
    planID = base.planID
    photoID = base.photoID
    typedSource = base.source
  }

  public var id: MeasuredLength.ID { base.id }

  public var projectID: Project.ID { base.projectID }

  public var isNew: Bool { original == nil }

  public var canChooseRoom: Bool { canChoose(base.roomID) }
  public var canChoosePlan: Bool { canChoose(base.planID) && (base.planID != nil || !isLineOnPage) }
  public var canChoosePhoto: Bool { canChoose(base.photoID) && (base.photoID != nil || !isLineOnPage) }

  private func canChoose(_ id: UUID?) -> Bool { base.replacesID == nil || id == nil }

  private var isLineOnPage: Bool {
    if case .pageLine = base.placement { true } else { false }
  }

  public var sources: [MeasurementSource] {
    let typed: [MeasurementSource] = [.tape, .laser, .plan, .other]
    if let original { return typed.filter { $0.status == original.status } }
    return replaced == nil ? typed : MeasurementSource.confirmed
  }

  public var source: MeasurementSource {
    get { entry.laserValue == nil ? typedSource : .laser }
    set {
      guard newValue != source else { return }
      entry.forgetLaser()
      typedSource = newValue
    }
  }

  public func measurement(at date: Date) -> MeasuredLength? {
    guard case .success(let length) = entry.result else { return nil }
    let isSameValue = length == original?.length && source == original?.source
    var result = base
    result.label = label.trimmingCharacters(in: .whitespacesAndNewlines)
    result.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
    result.roomID = roomID
    result.planID = planID
    result.photoID = photoID
    result.placement = placement
    result.length = length
    result.source = source
    result.deviceName = isSameValue ? base.deviceName : entry.laserValue?.deviceName
    result.measuringEdge = isSameValue ? base.measuringEdge : entry.laserValue?.edge
    result.measuredAt = isSameValue ? base.measuredAt : date
    return result
  }

  private var placement: MeasurementPlacement? {
    switch base.placement {
    case .pageLine:
      if base.planID == nil {
        photoID == base.photoID ? base.placement : nil
      } else {
        planID == base.planID ? base.placement : nil
      }
    default: roomID == base.roomID ? base.placement : nil
    }
  }
}
