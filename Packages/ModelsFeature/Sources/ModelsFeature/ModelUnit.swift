import ScribelineStore
import simd

extension ModelUnit {
  static let choices: [ModelUnit] = [.millimeters, .centimeters, .meters, .inches, .feet]

  var symbol: String {
    switch self {
    case .millimeters: "mm"
    case .centimeters: "cm"
    case .meters: "m"
    case .inches: "in"
    case .feet: "ft"
    }
  }

  static func guess(for extents: SIMD3<Float>) -> ModelUnit {
    extents.max() < 20 ? .meters : .millimeters
  }
}

extension UpAxis {
  var rotation: simd_quatf {
    switch self {
    case .y: simd_quatf(ix: 0, iy: 0, iz: 0, r: 1)
    case .z: simd_quatf(angle: -.pi / 2, axis: [1, 0, 0])
    }
  }
}
