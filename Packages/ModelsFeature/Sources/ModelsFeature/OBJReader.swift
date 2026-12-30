import Foundation

enum OBJReader {
  static func read(_ url: URL, companions: [URL]) throws -> ModelGeometry {
    var geometry = ModelGeometry()
    var library: [String: ModelGeometry.Material] = [:]
    let materialFiles = companions.filter { $0.hasExtension("mtl") }
    for file in materialFiles {
      try readMaterials(file, images: companions, into: &library, isMissingFiles: &geometry.isMissingFiles)
    }

    var partIndices: [String: Int] = [:]
    var material = ""
    var unfinished: ArraySlice<UInt8> = []
    for var line in textLines(try Data(contentsOf: url)) {
      if !unfinished.isEmpty { line = unfinished + line }
      guard line.first != UInt8(ascii: "#") else { continue }
      unfinished = line.last == UInt8(ascii: "\\") ? line.dropLast() : []
      guard unfinished.isEmpty else { continue }
      let words = words(line)
      switch words.first {
      case "v":
        try geometry.addPosition(words.dropFirst().prefix(3).map { Double($0) }[...])
      case "vt":
        let values = words.dropFirst().prefix(2).compactMap { Float($0) }.filter(\.isFinite)
        geometry.textures.append(values.count == 2 ? SIMD2(values) : .zero)
      case "vn":
        let values = words.dropFirst().prefix(3).compactMap { Float($0) }
        let normal = values.count == 3 ? SIMD3(values) : .zero
        geometry.normals.append(normal.length.isNormal ? normal / normal.length : .zero)
      case "f":
        let polygon = try words.dropFirst().prefix { !$0.hasPrefix("#") }.map { try corner($0, in: geometry) }
        guard polygon.count > 2 else { continue }
        if partIndices[material] == nil {
          partIndices[material] = geometry.parts.count
          geometry.parts.append(.init(material: library[material] ?? .init()))
        }
        let triangles = triangulate(polygon.map { geometry.positions[Int($0.position)] })
        geometry.parts[partIndices[material]!].corners += triangles.map { polygon[$0] }
      case "usemtl":
        material = value(of: line)
      case "mtllib":
        let name = value(of: line).lowercased()
        if !materialFiles.contains(where: { name.hasSuffix($0.lastPathComponent.lowercased()) }) {
          geometry.isMissingFiles = true
        }
      default:
        break
      }
    }
    return geometry
  }

  private static func readMaterials(
    _ file: URL, images: [URL], into library: inout [String: ModelGeometry.Material], isMissingFiles: inout Bool
  ) throws {
    var name = ""
    for line in textLines(try Data(contentsOf: file)) {
      let words = words(line)
      switch words.first?.lowercased() {
      case "newmtl":
        name = value(of: line)
        library[name] = .init()
      case "kd":
        let values = words.dropFirst().prefix(3).compactMap { Double($0) }.filter(\.isFinite)
        guard let red = values.first else { continue }
        library[name]?.color = values.count == 3 ? SIMD3(values) : SIMD3(repeating: red)
      case "d":
        guard let opacity = words.last.flatMap({ Double($0) }), opacity > 0 else { continue }
        library[name]?.opacity = min(opacity, 1)
      case "map_kd":
        let image = imageName(words, in: value(of: line)).lowercased()
        library[name]?.image = images.first { $0.lastPathComponent.lowercased() == image }
        if library[name]?.image == nil { isMissingFiles = true }
      default:
        break
      }
    }
  }

  private static func imageName(_ words: [Substring], in value: String) -> String {
    var path = value[...]
    var index = 1
    while index < words.count - 1, words[index].hasPrefix("-") {
      repeat {
        path = path.drop { !$0.isWhitespace }.drop { $0.isWhitespace }
        index += 1
      } while index < words.count - 1
        && (Double(words[index]) != nil || ["on", "off", "r", "g", "b", "m", "l", "z"].contains(words[index]))
    }
    let name = path.split { $0 == "/" || $0 == "\\" }.last ?? ""
    return name.trimmingCharacters(in: CharacterSet(charactersIn: " \t\""))
  }

  private static func value(of line: ArraySlice<UInt8>) -> String {
    let isSpace: (UInt8) -> Bool = { $0 == 0x20 || $0 == 0x09 }
    let value = line.drop(while: isSpace).drop { !isSpace($0) }
    let text = String(bytes: value, encoding: .utf8) ?? String(bytes: value, encoding: .isoLatin1) ?? ""
    return text.trimmingCharacters(in: .whitespaces)
  }

  private static func corner(_ word: Substring, in geometry: ModelGeometry) throws -> ModelGeometry.Corner {
    let numbers = word.split(separator: "/", omittingEmptySubsequences: false).map { Int($0) }
    func index(_ place: Int, _ count: Int) -> Int32? {
      guard place < numbers.count, let number = numbers[place] else { return nil }
      let index = number < 0 ? count + number : number - 1
      return (0..<count).contains(index) ? Int32(index) : nil
    }
    guard let position = index(0, geometry.positions.count) else { throw ModelImportError.unreadable }
    let normal = index(2, geometry.normals.count).flatMap { geometry.normals[Int($0)] == .zero ? nil : $0 }
    return .init(position: position, texture: index(1, geometry.textures.count) ?? -1, normal: normal ?? -1)
  }

  static func triangulate(_ points: [SIMD3<Float>]) -> [Int] {
    guard points.count > 3 else { return [0, 1, 2] }
    var normal = SIMD3<Float>.zero
    for index in 2..<points.count {
      normal += (points[index - 1] - points[0]).cross(points[index] - points[0])
    }
    func isLeft(_ point: Int, of start: Int, _ end: Int, by margin: Float = 0) -> Bool {
      let (edge, line) = (points[end] - points[start], points[point] - points[start])
      return edge.cross(line).dot(normal) > margin * edge.length * line.length * normal.length
    }

    var rest = Array(points.indices)
    var triangles: [Int] = []
    while rest.count > 3 {
      func neighbours(_ index: Int) -> (Int, Int, Int) {
        (rest[(index + rest.count - 1) % rest.count], rest[index], rest[(index + 1) % rest.count])
      }
      let ear = rest.indices.first { index in
        let (a, b, c) = neighbours(index)
        return isLeft(c, of: a, b)
          && !rest.contains {
            ![points[a], points[b], points[c]].contains(points[$0])
              && isLeft($0, of: a, b) && isLeft($0, of: b, c) && !isLeft($0, of: a, c, by: 1e-5)
          }
      }
      let (a, b, c) = neighbours(ear ?? 1)
      triangles += [a, b, c]
      rest.remove(at: ear ?? 1)
    }
    return triangles + rest
  }
}
