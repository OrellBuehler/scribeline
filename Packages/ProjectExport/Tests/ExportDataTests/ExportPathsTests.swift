import Foundation
import ScribelineStore
import Testing

@testable import ExportData

@Suite struct ExportPathsTests {
  @Test(arguments: [
    ("Küche", "Küche"), ("Ku\u{0308}che", "Küche"), ("a/b\\c:d", "a-b-c-d"), ("..", "Untitled"), ("", "Untitled"),
    (" .hidden. ", "hidden"), ("two\nlines", "two-lines"), ("Oak 2.0", "Oak 2.0"),
    ("NUL", "_NUL"), ("com1.obj", "_com1.obj"), ("Connor", "Connor"),
  ])
  func cleansNames(name: String, expected: String) {
    #expect(Array(cleaned(name).unicodeScalars) == Array(expected.unicodeScalars))
  }

  @Test func shortensLongNames() {
    let name = cleaned(String(repeating: "👩‍👩‍👧‍👦", count: 80))
    #expect(name.utf8.count <= 120)
    #expect(name.allSatisfy { $0 == "👩‍👩‍👧‍👦" })
  }

  @Test func keepsSameNamesApart() throws {
    let database = try appDatabase()
    try database.write { db in
      let project = Project(name: "House")
      try Project.insert { project }.execute(db)
      var expected: [StoredFile.ID: String] = [:]
      for (name, folder) in [("Chair", "Chair"), ("chair", "chair 2"), ("../..", "-")] {
        let file = try StoredFile.add(Data(), name: "../model.obj", to: project.id, in: db)
        let texture = try StoredFile.add(Data(), name: "textures/oak.png", to: project.id, in: db)
        expected[file.id] = "models/\(folder)/model.obj"
        expected[texture.id] = "models/\(folder)/textures/oak.png"
        try ModelAsset.insert {
          ModelAsset(
            projectID: project.id, name: name, usdzFileID: file.id, originalFileIDs: [file.id, texture.id],
            width: .zero, height: .zero, depth: .zero, addedAt: Date(timeIntervalSince1970: Double(expected.count)))
        }
        .execute(db)
      }
      for path in ["files/README", "files/readme 2", "files/a-b"] {
        let name = path == "files/a-b" ? "a:b" : String(path.dropFirst(6).prefix(6))
        let file = try StoredFile.add(Data(), name: name, to: project.id, in: db)
        try StoredFile.find(file.id)
          .update { $0.addedAt = Date(timeIntervalSince1970: Double(expected.count)) }
          .execute(db)
        expected[file.id] = path
      }
      let files = try StoredFile.order(by: \.addedAt).fetchAll(db)
      #expect(ExportPaths(for: try ProjectManifest(of: project, in: db), files: files).files == expected)
    }
  }
}
