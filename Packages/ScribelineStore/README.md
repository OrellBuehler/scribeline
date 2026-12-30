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

Deleting a record also deletes its files and clears links to it. Deleting a step deletes its photos. Deleting a photo deletes the lengths read from it with LiDAR; other lengths stay. Deleting a room keeps its steps, plans and measurements. A PDF stays until its last plan is gone. A file belongs to one record, except for plans that share a PDF.

## iCloud

Both parts are off until the person turns them on, and the app works fully without them.

- **Sync** copies every change to the person's other devices, deletions included. `bootstrapDatabase` creates the sync engine but does not start it. It notes changes while it is stopped and sends them when it starts. After a switch to another iCloud account, `sendEverythingToNewAccount()` uploads the projects again.
- **Backups** are older versions in the app's iCloud Drive folder, one folder per device:

```swift
let folder = await Backup.folderInICloud(for: device)
let backup = try await database.makeBackup(in: folder)
let missing = try await database.restore([projectID], from: backup)
```

A backup is a small copy of the database without file contents. The contents lie next to it in `Files`, once for all backups. `restore` puts a project back exactly as it was: it brings back what was deleted, removes what was added since, and leaves other projects alone. It returns how many files are not in the folder yet. `Backup.removeOld(in:keeping:)` keeps everything from the last two days, then the last 7 days and 8 weeks that have a backup, and the backup that is open. It removes nothing if it cannot read one of the backups it keeps.

Backups read the tables from the schema, so a new table is included as long as it belongs to a project through its foreign key. `coversEveryTable` fails if it does not.

## Previews and tests

```swift
#Preview(traits: .dependencies { try $0.bootstrapSampleDatabase() }) { … }
```

Dates are stored in milliseconds, so compare IDs rather than whole records in tests that use `Date()`.

`appDatabase()` returns an empty temporary database in tests, and `SampleData.insert(in:)` fills it.

## Changing the schema

The first migration is open until the first build is on a phone. After that, add a new migration and never edit an old one. The limits for tables are in the ScribelineCore README.

iCloud needs to know every table and column too. After a change, write the CloudKit schema again:

```sh
WRITE_CLOUDKIT_SCHEMA=1 swift test --package-path Packages/ScribelineStore --filter CloudSchemaTests
```

Tables and columns cannot be renamed or removed, and their type cannot change, once the schema is deployed to production.
