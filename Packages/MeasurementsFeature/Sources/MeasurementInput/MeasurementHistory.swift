import ScribelineCore

extension Sequence<MeasuredLength> {
  public var current: [MeasuredLength] {
    let replaced = Set(compactMap(\.replacesID))
    return filter { !replaced.contains($0.id) }
  }

  public func replaced(by measurement: MeasuredLength) -> [MeasuredLength] {
    let byID = Dictionary(map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
    var seen: Set = [measurement.id]
    var result: [MeasuredLength] = []
    var next = measurement.replacesID
    while let id = next, seen.insert(id).inserted, let older = byID[id] {
      result.append(older)
      next = older.replacesID
    }
    return result
  }
}
