import ScribelineCore

extension RoomShape {
  func outlineStatus(measurements: [MeasuredLength]) -> MeasurementStatus {
    let replaced = Set(measurements.compactMap(\.replacesID))
    let confirmed = measurements.filter { $0.status == .confirmed && !replaced.contains($0.id) }
    var open: [WallSegment] = []
    for segment in segments {
      let newest =
        confirmed
        .filter { $0.placement == .wallLength(segment.id) }
        .max { $0.measuredAt < $1.measuredAt }
      if let newest {
        guard abs((newest.length - segment.length).tenthsOfMillimeter) <= 20 else { return .estimated }
      } else {
        open.append(segment)
      }
    }
    switch open.count {
    case 0, 1: return walls.count >= 3 ? .confirmed : .estimated
    case 2:
      let first = open[0].direction
      let second = open[1].direction
      let isParallel = abs(first.cross(second)) < 0.1 * first.length * second.length
      return isParallel ? .estimated : .confirmed
    default: return .estimated
    }
  }
}

extension WallSegment {
  fileprivate var direction: Point { Point(end) - Point(start) }
}
