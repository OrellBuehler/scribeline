import Foundation

struct ModelGeometry: Sendable {
  struct Corner: Hashable, Sendable {
    var position: Int32
    var texture: Int32 = -1
    var normal: Int32 = -1
  }

  struct Material: Sendable {
    var color = SIMD3<Double>(repeating: 0.8)
    var opacity = 1.0
    var image: URL?
  }

  struct Part: Sendable {
    var material: Material
    var corners: [Corner] = []
  }

  private(set) var positions: [SIMD3<Float>] = []
  private(set) var origin: SIMD3<Double>?
  var textures: [SIMD2<Float>] = []
  var normals: [SIMD3<Float>] = []
  var parts: [Part] = []
  var isMissingFiles = false

  init() {}

  init(contentsOf url: URL, companions: [URL] = []) throws {
    if url.hasExtension("obj") {
      self = try OBJReader.read(url, companions: companions)
    } else {
      self = try STLReader.read(url)
    }
    addMissingNormals()
    parts.removeAll { $0.corners.isEmpty }
    guard !parts.isEmpty else { throw ModelImportError.unreadable }
  }

  var extents: SIMD3<Float> {
    var low = SIMD3<Float>(repeating: .infinity)
    var high = -low
    for part in parts {
      for corner in part.corners {
        low = pointwiseMin(low, positions[Int(corner.position)])
        high = pointwiseMax(high, positions[Int(corner.position)])
      }
    }
    return high - low
  }

  mutating func addPosition(_ words: ArraySlice<Double?>) throws {
    let values = words.compactMap { $0 }.filter(\.isFinite)
    guard values.count == 3 else { throw ModelImportError.unreadable }
    let position = SIMD3(values[0], values[1], values[2])
    let origin = origin ?? position
    self.origin = origin
    let offset = SIMD3<Float>(position - origin)
    guard offset.max() < 1e8, offset.min() > -1e8 else { throw ModelImportError.unreadable }
    positions.append(offset)
  }

  private mutating func addMissingNormals() {
    var directions: [SIMD3<Float>] = []
    for index in parts.indices {
      let corners = parts[index].corners
      parts[index].corners = []
      for start in stride(from: 0, to: corners.count, by: 3) {
        let triangle = corners[start..<start + 3]
        let points = triangle.map { positions[Int($0.position)] }
        let direction = (points[1] - points[0]).cross(points[2] - points[0])
        guard direction.length > 1e-18 else { continue }
        parts[index].corners += triangle
        directions.append(direction)
      }
    }

    let corners = parts.flatMap(\.corners)
    guard corners.contains(where: { $0.normal < 0 }) else { return }
    var starts = [Int](repeating: 0, count: positions.count + 1)
    for corner in corners { starts[Int(corner.position) + 1] += 1 }
    for index in positions.indices { starts[index + 1] += starts[index] }
    var next = starts
    var around = [Int](repeating: 0, count: corners.count)
    for (index, corner) in corners.enumerated() {
      around[next[Int(corner.position)]] = index / 3
      next[Int(corner.position)] += 1
    }

    let units = directions.map { $0 / $0.length }
    var known: [SIMD4<Int32>: Int32] = [:]
    var index = 0
    for part in parts.indices {
      for corner in parts[part].corners.indices {
        defer { index += 1 }
        guard parts[part].corners[corner].normal < 0 else { continue }
        let position = parts[part].corners[corner].position
        var sum = SIMD3<Float>.zero
        for triangle in around[starts[Int(position)]..<starts[Int(position) + 1]]
        where units[triangle].dot(units[index / 3]) > 0.8 {
          sum += directions[triangle]
        }
        let normal = sum / sum.length
        let rounded = SIMD3<Int32>(normal * 1000, rounding: .toNearestOrEven)
        let key = SIMD4(rounded, position)
        if known[key] == nil {
          known[key] = Int32(normals.count)
          normals.append(normal)
        }
        parts[part].corners[corner].normal = known[key]!
      }
    }
  }
}

extension SIMD3<Float> {
  var length: Float { dot(self).squareRoot() }

  func dot(_ other: Self) -> Float {
    (self * other).sum()
  }

  func cross(_ other: Self) -> Self {
    Self(y * other.z - z * other.y, z * other.x - x * other.z, x * other.y - y * other.x)
  }
}

func textLines(_ data: Data) -> [ArraySlice<UInt8>] {
  let mark: [UInt8] = [0xEF, 0xBB, 0xBF]
  return [UInt8](data)[(data.starts(with: mark) ? 3 : 0)...].split { $0 == 0x0A || $0 == 0x0D }
}

func words(_ line: ArraySlice<UInt8>) -> [Substring] {
  line.split { $0 == 0x20 || $0 == 0x09 }.map { Substring(decoding: $0, as: UTF8.self) }
}
