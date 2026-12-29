import Foundation
import ScribelineStore

struct ModelSize: Equatable, Sendable {
  var width: Length
  var depth: Length
  var height: Length

  init(width: Length, depth: Length, height: Length) {
    self.width = width
    self.depth = depth
    self.height = height
  }

  init?(extents: SIMD3<Float>, unit: ModelUnit = .meters, upAxis: UpAxis = .y) {
    let lengths = [extents.x, extents.y, extents.z].compactMap {
      Length(checking: Double($0) * unit.meters, in: .meters)
    }
    guard lengths.count == 3, lengths.max()! > .zero else { return nil }
    switch upAxis {
    case .y: self.init(width: lengths[0], depth: lengths[2], height: lengths[1])
    case .z: self.init(width: lengths[0], depth: lengths[1], height: lengths[2])
    }
  }

  init(_ model: ModelAsset) {
    self.init(width: model.width, depth: model.depth, height: model.height)
  }

  var formatted: String {
    [width, depth, height].map(Self.millimeters).joined(separator: " × ") + "\u{00A0}mm"
  }

  static func millimeters(_ length: Length) -> String {
    length.millimeters.formatted(.number.precision(.fractionLength(0)).grouping(.never))
  }

  func matches(_ other: ModelSize) -> Bool {
    let tolerance = max(1, max(width, depth, height).rawValue / 1000)
    return zip([width, depth, height], [other.width, other.depth, other.height])
      .allSatisfy { abs($0.rawValue - $1.rawValue) <= tolerance }
  }
}
