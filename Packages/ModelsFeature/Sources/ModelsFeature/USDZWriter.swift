import Foundation
import ScribelineStore

enum USDZWriter {
  static func write(_ geometry: ModelGeometry, unit: ModelUnit, upAxis: UpAxis, to destination: URL) throws {
    var images: [URL] = []
    var files: [(name: String, data: Data)] = []
    var meshes = ""
    var materials = ""
    for (index, part) in geometry.parts.enumerated() {
      var texture: String?
      if let image = part.material.image {
        if !images.contains(image) { images.append(image) }
        texture = "textures/\(images.firstIndex(of: image)!).\(image.pathExtension.lowercased())"
        if !files.contains(where: { $0.name == texture }) { files.append((texture!, try Data(contentsOf: image))) }
      }
      meshes += mesh(part, index: index, geometry: geometry, unit: unit, upAxis: upAxis)
      materials += material(part.material, index: index, texture: texture)
    }
    let scene = """
      #usda 1.0
      (
        defaultPrim = "Model"
        metersPerUnit = 1
        upAxis = "Y"
      )
      def Xform "Model" (
        kind = "component"
      )
      {
      \(meshes)def Scope "Materials"
      {
      \(materials)}
      }

      """
    try archive([("model.usda", Data(scene.utf8))] + files).write(to: destination)
  }

  private static func mesh(
    _ part: ModelGeometry.Part, index: Int, geometry: ModelGeometry, unit: ModelUnit, upAxis: UpAxis
  ) -> String {
    var known: [ModelGeometry.Corner: Int] = [:]
    var corners: [ModelGeometry.Corner] = []
    let indices = part.corners.map { corner in
      if let index = known[corner] { return index }
      known[corner] = corners.count
      corners.append(corner)
      return corners.count - 1
    }
    let points = corners.map { upright(SIMD3<Double>(geometry.positions[Int($0.position)]) * unit.meters, upAxis) }
    let normals = corners.map { upright(SIMD3<Double>(geometry.normals[Int($0.normal)]), upAxis) }
    let low = points.reduce(points[0], pointwiseMin)
    let high = points.reduce(points[0], pointwiseMax)

    var text = """
      def Mesh "part\(index)" (
        prepend apiSchemas = ["MaterialBindingAPI"]
      )
      {
      uniform bool doubleSided = 1
      float3[] extent = [\(vector(low)), \(vector(high))]
      int[] faceVertexCounts = [\(repeatElement("3", count: indices.count / 3).joined(separator: ","))]
      int[] faceVertexIndices = [\(indices.map(String.init).joined(separator: ","))]
      point3f[] points = [\(points.map(vector).joined(separator: ","))]
      normal3f[] normals = [\(normals.map(vector).joined(separator: ","))] (
        interpolation = "vertex"
      )

      """
    if part.material.image != nil {
      let textures = corners.map { $0.texture < 0 ? .zero : geometry.textures[Int($0.texture)] }
      text += """
        texCoord2f[] primvars:st = [\(textures.map { "(\($0.x),\($0.y))" }.joined(separator: ","))] (
          interpolation = "vertex"
        )

        """
    }
    return text + """
      uniform token subdivisionScheme = "none"
      rel material:binding = </Model/Materials/material\(index)>
      }

      """
  }

  private static func material(_ material: ModelGeometry.Material, index: Int, texture: String?) -> String {
    let path = "/Model/Materials/material\(index)"
    var color = "color3f inputs:diffuseColor = \(vector(linear(material.color)))"
    var shaders = ""
    if let texture {
      color = "color3f inputs:diffuseColor.connect = <\(path)/image.outputs:rgb>"
      shaders = """
        def Shader "image"
        {
        uniform token info:id = "UsdUVTexture"
        asset inputs:file = @\(texture)@
        token inputs:sourceColorSpace = "sRGB"
        float2 inputs:st.connect = <\(path)/position.outputs:result>
        token inputs:wrapS = "repeat"
        token inputs:wrapT = "repeat"
        float3 outputs:rgb
        }
        def Shader "position"
        {
        uniform token info:id = "UsdPrimvarReader_float2"
        string inputs:varname = "st"
        float2 outputs:result
        }

        """
    }
    return """
      def Material "material\(index)"
      {
      token outputs:surface.connect = <\(path)/surface.outputs:surface>
      def Shader "surface"
      {
      uniform token info:id = "UsdPreviewSurface"
      \(color)
      float inputs:metallic = 0
      float inputs:opacity = \(material.opacity)
      float inputs:roughness = 0.8
      token outputs:surface
      }
      \(shaders)}

      """
  }

  private static func upright(_ vector: SIMD3<Double>, _ upAxis: UpAxis) -> SIMD3<Double> {
    switch upAxis {
    case .y: vector
    case .z: SIMD3(vector.x, vector.z, -vector.y)
    }
  }

  private static func vector(_ vector: SIMD3<Double>) -> String {
    let rounded = (vector * 1_000_000).rounded(.toNearestOrEven) / 1_000_000
    return "(\(rounded.x),\(rounded.y),\(rounded.z))"
  }

  private static func linear(_ color: SIMD3<Double>) -> SIMD3<Double> {
    var linear = color.clamped(lowerBound: .zero, upperBound: .one)
    for index in linear.indices {
      linear[index] = linear[index] <= 0.04045 ? linear[index] / 12.92 : pow((linear[index] + 0.055) / 1.055, 2.4)
    }
    return linear
  }

  private static func archive(_ files: [(name: String, data: Data)]) -> Data {
    var archive = Data()
    var directory = Data()
    for (name, data) in files {
      let start = archive.count
      let sizes = Data(littleEndian: checksum(data), UInt32(data.count), UInt32(data.count))
      let padding = 64 - (start + 30 + name.utf8.count + 4) % 64
      let time = Data(littleEndian: UInt16(0), 0, 0, 0x5C21)

      archive += Data(littleEndian: UInt32(0x0403_4B50)) + Data(littleEndian: UInt16(20)) + time + sizes
      archive += Data(littleEndian: UInt16(name.utf8.count), UInt16(padding + 4)) + Data(name.utf8)
      archive += Data(littleEndian: UInt16(0x1986), UInt16(padding)) + Data(count: padding) + data

      directory += Data(littleEndian: UInt32(0x0201_4B50)) + Data(littleEndian: UInt16(20), 20) + time + sizes
      directory += Data(littleEndian: UInt16(name.utf8.count), 0, 0, 0, 0) + Data(littleEndian: UInt32(0), UInt32(start))
      directory += Data(name.utf8)
    }
    let end = Data(littleEndian: UInt32(directory.count), UInt32(archive.count))
    return archive + directory + Data(littleEndian: UInt32(0x0605_4B50))
      + Data(littleEndian: UInt16(0), 0, UInt16(files.count), UInt16(files.count)) + end + Data(count: 2)
  }

  private static let checksums = (0..<256 as Range<UInt32>).map { value in
    (0..<8).reduce(value) { sum, _ in sum & 1 == 1 ? 0xEDB8_8320 ^ (sum >> 1) : sum >> 1 }
  }

  private static func checksum(_ data: Data) -> UInt32 {
    ~data.reduce(~0) { checksums[Int(($0 ^ UInt32($1)) & 0xFF)] ^ ($0 >> 8) }
  }
}

extension Data {
  fileprivate init<Number: FixedWidthInteger>(littleEndian numbers: Number...) {
    self.init()
    for number in numbers {
      Swift.withUnsafeBytes(of: number.littleEndian) { append(contentsOf: $0) }
    }
  }
}
