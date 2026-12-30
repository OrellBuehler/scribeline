# ScribelineStore

The database, the files and iCloud sync. `import ScribelineStore` also brings in ScribelineCore and [SQLiteData](https://github.com/pointfreeco/sqlite-data).

## Read and write

```swift
@FetchAll(Step.where { $0.projectID.eq(projectID) }.order(by: \.position)) var steps
@Dependency(\.defaultDatabase) var database

try await database.write { db in
  try Step.insert { Step(projectID: projectID, title: "Lay the underlay") }.execute(db)
  try Step.find(step.id).update { $0.completedAt = #bind(Date()) }.execute(db)
}
```

## Files

```swift
let file = try await database.addFile(at: pickedURL, to: projectID)
let url = try await database.fileURL(for: file.id)
```

- Inside a write, `StoredFile.add(data, name:, to:, in: db)` saves a file and the record that uses it together.
- `copyFiles(_:to:)` puts several files into one folder and keeps relative names such as `textures/oak.png`, which an OBJ needs.
- File contents live in their own table, so they sync like everything else. `fileURL(for:)` returns a cached copy. Never write to it. It returns `nil` while iCloud has not delivered the content yet.

## Deleting

Deleting a record also deletes its files and clears links to it. Deleting a step deletes its photos. Deleting a room keeps its steps, plans and measurements. A PDF stays until its last plan is gone. A file belongs to one record, except for plans that share a PDF.

## Previews and tests

```swift
#Preview(traits: .dependencies { try $0.bootstrapSampleDatabase() }) { … }
```

Dates are stored in milliseconds, so compare IDs rather than whole records in tests that use `Date()`.

`appDatabase()` returns an empty temporary database in tests, and `SampleData.insert(in:)` fills it.

## Changing the schema

The first migration is open until the first build is on a phone. After that, add a new migration and never edit an old one. The limits for tables are in the ScribelineCore README.
