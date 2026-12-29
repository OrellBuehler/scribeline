# Scribeline

A native iOS app for people who build at home. It takes a project from the first measurement to the last screw: measure the room, plan the piece, buy the material, work through the steps.

Requires iOS 26. Scanning needs a device with a LiDAR sensor.

## Layout

| Path | Holds |
| --- | --- |
| `Packages/ScribelineCore` | Shared types and calculations. Builds and tests on Linux. |
| `Packages/ScribelineStore` | Database, files and iCloud sync |
| `Packages/ScribelineUI` | Colours, type and shared SwiftUI components |
| `Packages/ProjectsFeature` | Projects, rooms and checklists |
| `Packages/MeasurementsFeature` | Typed measurements and laser measures |
| `Packages/RoomScanFeature` | Room scan and measured photos |
| `Packages/PlansFeature` | Architectural plans |
| `Packages/ModelsFeature` | 3D models |
| `Packages/FloorPlanner` | Floor area, cutting waste and packs |
| `Packages/ProjectExport` | Export of a project as a ZIP |
| `Packages/ShoppingFeature` | Shopping list, products from shop pages and barcode scanner |

`App` holds the app target and `Config` its settings. The app only wires the packages together. Feature packages depend on Core, Store and UI, never on each other.

## Conventions

- Packages use `swift-tools-version: 6.2` and `platforms: [.iOS(.v26)]`, and name their library after the folder.
- Every package has at least one test. CI finds each folder in `Packages` by itself and tests it on an iPhone simulator. A pull request tests only what it changed, and everything if it touches a shared package or the project file. Pictures that a test saves to the folder in `GALLERY_DIR` are attached to the CI run.
- The simulator has no LiDAR and no Bluetooth, so logic that can be tested stays out of the capture and device code.
- The app speaks English and German. English texts are the keys in the code, German goes into the `Localizable.xcstrings` of the same package, or the ones in `App` for the app target. In a package, every text needs `bundle: .module`. German uses "du" and the Swiss spelling with ss.
- Numbers, lengths, dates and prices come from formatters, never from text put together by hand.
- No scans, plans or photos of private homes as test data. This repository is public.

## Run the app

Open `Scribeline.xcodeproj` in Xcode 27 and run it on an iPhone 17 simulator. The launch argument `-sampleData` starts with sample projects in a temporary database, without sync. `-settings` opens the settings.

To run it on an iPhone, create `Config/Local.xcconfig`. Git ignores this file.

```
DEVELOPMENT_TEAM = YOURTEAMID
```

iCloud sync needs a paid Apple Developer account. Without one, add an empty `CODE_SIGN_ENTITLEMENTS =` line and your own `PRODUCT_BUNDLE_IDENTIFIER`. The app then works on this device only.

## Tests

```sh
swift test --package-path Packages/ScribelineCore
swift test --package-path Packages/ScribelineStore
```

Both run on Linux and macOS with Swift 6.4. Linux needs `libsqlite3-dev`.
