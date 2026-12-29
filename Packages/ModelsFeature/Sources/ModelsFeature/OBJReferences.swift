import Foundation

struct OBJReferences {
  private let materialFiles: [String]
  private let imageLines: [String]

  init(model: URL, materials: [URL]) {
    guard model.hasExtension("obj") else {
      materialFiles = []
      imageLines = []
      return
    }
    let handle = try? FileHandle(forReadingFrom: model)
    let start = (try? handle?.read(upToCount: 1 << 16)) ?? Data()
    try? handle?.close()
    materialFiles = Self.lines(start)
      .filter { $0.hasPrefix("mtllib ") }
      .map { $0.dropFirst("mtllib ".count).trimmingCharacters(in: .whitespaces) }
    imageLines = materials
      .flatMap { Self.lines((try? Data(contentsOf: $0)) ?? Data()) }
      .filter { $0.lowercased().hasPrefix("map_") || $0.lowercased().hasPrefix("bump ") }
  }

  func path(for image: String) -> String {
    for line in imageLines where line.lowercased().hasSuffix(image.lowercased()) {
      let name = String(line.suffix(image.count))
      let start = line.dropLast(image.count)
      guard start.hasSuffix("/") else {
        if start.last?.isWhitespace == true { return name }
        continue
      }
      let folders = start.split(whereSeparator: \.isWhitespace).last?.split(separator: "/") ?? []
      let isInside = !folders.contains("..") && !folders.contains { $0.contains(":") }
      return isInside ? (folders.filter { $0 != "." }.map(String.init) + [name]).joined(separator: "/") : name
    }
    return image
  }

  func isMissingFiles(besides picked: [String]) -> Bool {
    let picked = picked.map { $0.lowercased() }
    return (materialFiles + imageLines).contains { reference in
      !picked.contains { reference.lowercased().hasSuffix($0) }
    }
  }

  private static func lines(_ data: Data) -> [String] {
    String(decoding: data, as: UTF8.self)
      .split(whereSeparator: \.isNewline)
      .map { $0.trimmingCharacters(in: .whitespaces) }
  }
}
