import Foundation

struct ReadableOBJ {
  let url: URL
  let isMissingFiles: Bool

  init(_ model: URL, companions: [URL], in folder: URL) throws {
    let data = try Data(contentsOf: model, options: .mappedIfSafe)
    let start = data.prefix(1 << 16)
    let end = start.count == data.count ? data.endIndex : start.lastIndex(of: 0x0A).map { $0 + 1 } ?? data.startIndex
    let lines = Self.lines(data[..<end])
    let libraries = lines.filter { Self.words($0).first == "mtllib" }
    let materials = companions.filter { $0.hasExtension("mtl") }
    var isMissingFiles = libraries.contains { line in
      !materials.contains { Self.text(line).lowercased().hasSuffix($0.lastPathComponent.lowercased()) }
    }
    guard !materials.isEmpty else {
      url = model
      self.isMissingFiles = isMissingFiles
      return
    }

    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    var images: [String: String] = [:]
    for (index, image) in companions.filter({ !$0.hasExtension("mtl") }).enumerated() {
      let name = "texture\(index).\(image.pathExtension.lowercased())"
      try FileManager.default.copyItem(at: image, to: folder.appending(path: name))
      images[image.lastPathComponent.lowercased()] = name
    }
    var material: [String] = []
    for line in try materials.flatMap({ try Self.lines(Data(contentsOf: $0)) }) {
      if let reference = Self.imageReference(in: line) {
        if let image = images[reference.name.lowercased()] {
          material.append(reference.start + image)
        } else {
          isMissingFiles = true
        }
      } else {
        material.append(line)
      }
    }
    try Self.data(material).write(to: folder.appending(path: "materials.mtl"))

    url = folder.appending(path: "model.obj")
    self.isMissingFiles = isMissingFiles
    try Self.data(["mtllib materials.mtl"] + lines.filter { !libraries.contains($0) }).write(to: url)
    let handle = try FileHandle(forWritingTo: url)
    defer { try? handle.close() }
    try handle.seekToEnd()
    try handle.write(contentsOf: data[end...])
  }

  private static func imageReference(in line: String) -> (start: String, name: String)? {
    let words = words(line)
    guard let keyword = words.first?.lowercased(),
      keyword.hasPrefix("map_") || ["bump", "norm", "disp"].contains(keyword)
    else { return nil }
    var index = 1
    while index < words.count, words[index].hasPrefix("-") {
      index += 1
      while index < words.count - 1, Double(words[index]) != nil || ["on", "off", "r", "g", "b", "m", "l", "z"].contains(words[index]) {
        index += 1
      }
    }
    guard index < words.count else { return nil }
    let path = text(String(line[words[index].startIndex...])).trimmingCharacters(in: CharacterSet(charactersIn: " \t\""))
    let name = path.split { $0 == "/" || $0 == "\\" }.last ?? ""
    return (String(line[..<words[index].startIndex]), String(name))
  }

  private static func words(_ line: String) -> [Substring] {
    line.split { $0 == " " || $0 == "\t" }
  }

  private static func lines(_ data: Data) -> [String] {
    (String(data: data, encoding: .isoLatin1) ?? "")
      .split { $0 == "\n" || $0 == "\r\n" || $0 == "\r" }
      .map(String.init)
  }

  private static func data(_ lines: [String]) -> Data {
    Data((lines.joined(separator: "\n") + "\n").unicodeScalars.map { UInt8($0.value) })
  }

  private static func text(_ line: String) -> String {
    String(decoding: line.unicodeScalars.map { UInt8($0.value) }, as: UTF8.self)
  }
}
