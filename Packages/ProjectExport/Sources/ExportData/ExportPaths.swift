import Foundation
import ScribelineStore

struct ExportPaths {
  private(set) var files: [StoredFile.ID: String] = [:]
  private(set) var drawings: [Plan.ID: String] = [:]
  private var taken: Set<String> = []

  init(for manifest: ProjectManifest, files stored: [StoredFile]) {
    let storedNames = Dictionary(uniqueKeysWithValues: stored.map { ($0.id, $0.name) })
    let stepTitles = Dictionary(uniqueKeysWithValues: manifest.steps.map { ($0.id, $0.title) })
    let roomNames = Dictionary(uniqueKeysWithValues: manifest.rooms.map { ($0.id, $0.name) })

    for photo in manifest.photos {
      let day = photo.takenAt.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
      let titles = [photo.caption, photo.stepID.flatMap { stepTitles[$0] }, photo.roomID.flatMap { roomNames[$0] }]
      let title = titles.compactMap(\.self).first { !$0.isEmpty } ?? "Photo"
      add(photo.fileID, named: storedNames[photo.fileID], as: "\(day) \(title)", to: photo.showsResult ? "photos/finished" : "photos")
      guard let depthID = photo.depthFileID, let photoName = files[photo.fileID].map(FileName.init) else { continue }
      add(depthID, named: storedNames[depthID], as: photoName.stem, to: "photos/depth")
    }
    for room in manifest.rooms {
      let ids = [room.scanFileID, room.scanModelFileID].compactMap(\.self).filter { storedNames[$0] != nil }
      guard !ids.isEmpty else { continue }
      let folder = claim(room.name, in: "scans")
      for id in ids { add(id, named: storedNames[id], to: folder) }
    }
    for plan in manifest.plans {
      add(plan.fileID, named: storedNames[plan.fileID], to: "plans")
      drawings[plan.id] = claim(plan.title, extension: "papermarkup", in: "plans/drawings")
    }
    for model in manifest.models {
      let folder = claim(model.name, in: "models")
      for id in model.originalFileIDs + [model.usdzFileID].compactMap(\.self) {
        add(id, named: storedNames[id], to: folder)
      }
    }
    for purchase in manifest.purchases {
      guard let id = purchase.imageFileID else { continue }
      add(id, named: storedNames[id], as: purchase.name, to: "purchases")
    }
    for file in stored { add(file.id, named: file.name, to: "files") }
  }

  private mutating func add(_ id: StoredFile.ID, named name: String?, as title: String? = nil, to folder: String) {
    guard let name, files[id] == nil else { return }
    var parts = name.split(separator: "/").filter { $0 != "." && $0 != ".." }.map(String.init)
    let file = FileName(parts.popLast() ?? "")
    if title != nil { parts = [] }
    let subfolder = ([folder] + parts.map(cleaned)).joined(separator: "/")
    files[id] = claim(title ?? file.stem, extension: file.extension, in: subfolder)
  }

  private mutating func claim(_ name: String, extension suffix: String = "", in folder: String) -> String {
    let name = cleaned(name)
    let suffix = suffix.isEmpty ? "" : ".\(cleaned(suffix))"
    var path = "\(folder)/\(name)\(suffix)"
    var number = 2
    while !taken.insert(path.lowercased()).inserted {
      path = "\(folder)/\(name) \(number)\(suffix)"
      number += 1
    }
    return path
  }
}

private struct FileName {
  let stem: String
  let `extension`: String

  init(_ path: String) {
    let name = path.split(separator: "/").last ?? ""
    if let dot = name.lastIndex(of: "."), dot != name.startIndex {
      stem = String(name[..<dot])
      `extension` = String(name[name.index(after: dot)...])
    } else {
      stem = String(name)
      `extension` = ""
    }
  }
}

func cleaned(_ name: String) -> String {
  let unsafe = CharacterSet(charactersIn: "/\\:*?\"<>|\u{7F}").union(CharacterSet(charactersIn: "\0"..."\u{1F}"))
    .union(.newlines)
  let edges = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "."))
  var name = name.precomposedStringWithCanonicalMapping
    .components(separatedBy: unsafe).joined(separator: "-")
    .trimmingCharacters(in: edges)
  while name.utf8.count > 120 { name.removeLast() }
  name = name.trimmingCharacters(in: edges)
  if name.wholeMatch(of: /(?i)(con|prn|aux|nul|com\d|lpt\d)(\..*)?/) != nil { return "_\(name)" }
  return name.isEmpty ? "Untitled" : name
}
