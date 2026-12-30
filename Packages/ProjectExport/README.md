# ProjectExport

Exports one project as a ZIP with all of its data and files, and imports such a ZIP on another phone.

## In the app

```swift
.sheet(item: $exporting) { ExportView(project: $0) }
```

`ExportView` packs the project, shows what is inside and offers the share sheet. The ZIP stays in the temporary folder until the next export.

```swift
.importsProjects(isPicking: $isPickingZIP) { path = NavigationPath([$0]) }
```

Goes on the root view once. It lets the person pick a ZIP, takes ZIPs that are opened from AirDrop, Mail or Files, shows what is inside and imports it. While another sheet is open it waits until that one is closed. `Info.plist` has to name `public.zip-archive` as a document type.

## The ZIP

| Path | Holds |
| --- | --- |
| `project.json` | Every record of the project |
| `photos/` | Photos, named by date and caption, step or room |
| `photos/finished/` | Photos of the finished work |
| `photos/depth/` | Depth data of LiDAR photos, with the name of the photo |
| `scans/<room>/` | Room scan as JSON and USDZ |
| `plans/` | PDFs and images, as they were imported |
| `plans/drawings/` | What was drawn on a plan, as PaperKit data |
| `models/<model>/` | Original 3D files and the USDZ, with their relative names |
| `purchases/` | Product pictures from the shopping list |
| `files/` | Files no record above uses |

`project.json`:

- `format` is 1. Raise it when an older reader would misread the file. New fields alone don't need that.
- `lengthUnit` says how lengths are stored: whole tenths of a millimetre, so `52000` is 5.2 m. Coordinates on a plan are PDF points or image pixels.
- The records are the types of ScribelineCore as they are, so a new column is exported without a change here. Only `files` and `planDrawings` are types of this package. The rules for coordinates and links are in its README.
- `files` lists every stored file with its original name and its `path` in the ZIP. Records link to these by ID. A file without a `path` was not downloaded from iCloud yet.
- Dates are ISO 8601 in UTC with milliseconds.

## The import

The ZIP can come from anyone, so nothing in it is trusted:

- Everything gets a new ID and becomes a new project. An import can't change or replace a record that is already there. A name that is taken gets a number.
- It all happens in one transaction. If anything is wrong with the ZIP, nothing is imported.
- Files are found through `project.json` and go straight into the database. Paths in the ZIP are never used on disk. A file has to have the size and checksum the ZIP states, and one over 300 MB is left out, because the app would run out of memory.
- Numbers beyond ±1,000,000,000 (100 km) are refused, because lengths that overflow would crash the app each time it shows them. So are lists with more than 5,000 records (20,000 photos and files), which would make the project list hang.
- Names, titles and labels end after 500 characters, other texts after 100,000.
- What a screen can't show is left out: photos and plans without a file, room shapes with fewer than 3 or more than 500 walls, links that aren't `http` or `https`.

## Rules

- A new table needs a line in `ProjectManifest`. A test compares the export with the database schema and fails until it is there. A new column that links to a `StoredFile` needs a line in `ExportPaths` and in `missingFileCount`.
- A new column that isn't optional, and a new table, need a default in `fieldsAddedLater`, so that older ZIPs can still be imported. The test with `Fixtures/format-1.json` fails until it is there. Don't change that file.
- File names are cleaned for Windows, and names that differ only in case get a number. Models and rooms with the same name get their own folder, so the textures of an OBJ stay next to it.
- All reads happen in one transaction, so the ZIP shows the project at one moment. Files are read one at a time to keep memory low.

## Tests

`swift test` runs the tests of `ExportData`, which holds the export and the import, on Linux, which needs `libsqlite3-dev` and `zlib1g-dev`. The screen needs an iPhone simulator.
