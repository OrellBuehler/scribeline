import Foundation
import ScribelineStore

public struct DepthMap: Hashable, Codable, Sendable {
  public struct Lens: Hashable, Codable, Sendable {
    public var focalX: Double
    public var focalY: Double
    public var centerX: Double
    public var centerY: Double
    public var distortionX: Double
    public var distortionY: Double
    public var straightening: [Float]

    public init(
      focal: Vec2, center: Vec2, distortionCenter: Vec2? = nil, straightening: [Float] = []
    ) {
      (focalX, focalY) = (focal.x, focal.y)
      (centerX, centerY) = (center.x, center.y)
      (distortionX, distortionY) = (distortionCenter?.x ?? center.x, distortionCenter?.y ?? center.y)
      self.straightening = straightening
    }

    var isUsable: Bool {
      focalX > 0 && focalY > 0
        && [focalX, focalY, centerX, centerY, distortionX, distortionY].allSatisfy { abs($0) < 1_000_000 }
    }

    public func scaled(from size: Vec2, to other: Vec2) -> Lens {
      let (x, y) = (other.x / size.x, other.y / size.y)
      return Lens(
        focal: Vec2(focalX * x, focalY * y),
        center: Vec2(centerX * x, centerY * y),
        distortionCenter: Vec2(distortionX * x, distortionY * y),
        straightening: straightening
      )
    }
  }

  static let stepsPerMeter = 8000.0
  static let sides = 1...8192

  public let width: Int
  public let height: Int
  public let lens: Lens
  private let steps: Data

  public init?(width: Int, height: Int, meters: [Float], lens: Lens) {
    guard Self.sides.contains(width), Self.sides.contains(height), lens.isUsable, meters.count == width * height else {
      return nil
    }
    self.width = width
    self.height = height
    self.lens = lens
    var steps = Data(capacity: meters.count * 2)
    for value in meters {
      let scaled = (Double(value) * Self.stepsPerMeter).rounded()
      let step = scaled >= 1 && scaled <= 65_535 ? UInt16(scaled) : 0
      steps.append(UInt8(step & 0xFF))
      steps.append(UInt8(step >> 8))
    }
    self.steps = steps
  }

  public init(data: Data) throws {
    let map = try PropertyListDecoder().decode(DepthMap.self, from: data)
    guard Self.sides.contains(map.width), Self.sides.contains(map.height), map.lens.isUsable,
      map.steps.count == map.width * map.height * 2
    else { throw CocoaError(.coderReadCorrupt) }
    self = map
  }

  public func data() throws -> Data {
    let encoder = PropertyListEncoder()
    encoder.outputFormat = .binary
    return try encoder.encode(self)
  }

  public func depth(_ x: Int, _ y: Int) -> Double? {
    guard x >= 0, y >= 0, x < width, y < height else { return nil }
    let i = steps.startIndex + 2 * (y * width + x)
    let step = Int(steps[i]) | Int(steps[i + 1]) << 8
    return step == 0 ? nil : Double(step) / Self.stepsPerMeter
  }

  func straightened(_ point: Vec2) -> Vec2 {
    let table = lens.straightening
    guard table.count > 1 else { return point }
    let center = Vec2(lens.distortionX, lens.distortionY)
    let corner = Vec2(max(center.x, Double(width) - center.x), max(center.y, Double(height) - center.y))
    let reach = point - center
    let position = min(reach.length / corner.length, 1) * Double(table.count - 1)
    let index = min(Int(position), table.count - 2)
    let part = position - Double(index)
    let stretch = Double(table[index]) * (1 - part) + Double(table[index + 1]) * part
    return center + reach * (1 + stretch)
  }
}

public struct PhotoPoint: Hashable, Sendable {
  public var position: SIMD3<Double>
  public var isOnEdge: Bool

  public var distance: Double { (position * position).sum().squareRoot() }
}

public struct PhotoLength: Hashable, Sendable {
  public enum Doubt: Hashable, Sendable {
    case edge, far, short
  }

  public var length: Length
  public var doubts: [Doubt]
}

extension DepthMap {
  static let edgeStep = 0.05
  static let reliableDistance = 5.0
  static let reliableLength = 0.1

  public func point(at spot: Vec2) -> PhotoPoint? {
    guard (0...1).contains(spot.x), (0...1).contains(spot.y) else { return nil }
    let pixel = Vec2(spot.x * Double(width), spot.y * Double(height))
    let (column, row) = (Int(pixel.x), Int(pixel.y))
    let reach = max(1, max(width, height) / 250)
    var near: [Double] = []
    for y in (row - reach)...(row + reach) {
      for x in (column - reach)...(column + reach) {
        if let depth = depth(x, y) { near.append(depth) }
      }
    }
    near.sort()
    let surfaces = near.indices.lazy.map { first in
      near[first...].prefix { $0 < near[first] + max(Self.edgeStep, near[first] * 0.03) }
    }
    guard near.count > reach * reach, let surface = surfaces.first(where: { $0.count >= 2 * reach }) else { return nil }
    let depth = surface[surface.startIndex + surface.count / 2]
    let straight = straightened(pixel)
    return PhotoPoint(
      position: SIMD3(
        (straight.x - lens.centerX) / lens.focalX * depth,
        (straight.y - lens.centerY) / lens.focalY * depth,
        depth
      ),
      isOnEdge: surface.count < near.count
    )
  }

  public func length(from start: Vec2, to end: Vec2) -> PhotoLength? {
    guard let a = point(at: start), let b = point(at: end) else { return nil }
    let span = b.position - a.position
    let meters = (span * span).sum().squareRoot()
    guard let length = Length(checking: meters, in: .meters) else { return nil }
    var doubts: [PhotoLength.Doubt] = []
    if a.isOnEdge || b.isOnEdge { doubts.append(.edge) }
    if max(a.distance, b.distance) > Self.reliableDistance { doubts.append(.far) }
    if meters < Self.reliableLength { doubts.append(.short) }
    return PhotoLength(length: length, doubts: doubts)
  }
}
