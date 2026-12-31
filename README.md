# Scribeline

A native iOS app for people who build at home. It takes a project from the first measurement to the last screw: measure the room, plan the piece, buy the material, work through the steps.

Requires iOS 26. Scanning needs a device with a LiDAR sensor.

## Layout

| Path | Holds |
| --- | --- |
| `Packages/ScribelineCore` | Shared types and calculations. Builds and tests on Linux. |
| `Packages/ScribelineStore` | Database, files and iCloud sync |
| `Packages/ScribelineUI` | Colours, type and shared SwiftUI components |
| `Packages/Diagnostics` | Log of what happens in the app, shared from the settings |
| `Packages/ProjectsFeature` | Projects, rooms and checklists |
| `Packages/MeasurementsFeature` | Typed measurements and laser measures |
| `Packages/RoomScanFeature` | Room scan and measured photos |
| `Packages/PlansFeature` | Architectural plans |
| `Packages/ModelsFeature` | 3D models |
| `Packages/FloorPlanner` | Floor area, cutting waste and packs |
| `Packages/ProjectExport` | Export and import of a project as a ZIP |
| `Packages/ShoppingFeature` | Shopping list, products from shop pages and barcode scanner |

`App` holds the app target and `Config` its settings. The app only wires the packages together. Feature packages depend on Core, Store, UI and Diagnostics, never on each other.

## Conventions

- Packages use `swift-tools-version: 6.2` and `platforms: [.iOS(.v26)]`, and name their library after the folder.
- Every package has at least one test. CI finds each folder in `Packages` by itself and tests it on an iPhone simulator. A pull request tests only what it changed, and everything if it touches Diagnostics, a package whose name starts with Scribeline, or the workflows. Pictures that a test saves to the folder in `GALLERY_DIR` are attached to the CI run.
- The simulator has no LiDAR and no Bluetooth, so logic that can be tested stays out of the capture and device code.
- The app speaks English and German. English texts are the keys in the code, German goes into the `Localizable.xcstrings` of the same package, or the ones in `App` for the app target. In a package, every text needs `bundle: .module`. German uses "du" and the Swiss spelling with ss.
- Errors that a person notices go into the log: `withErrorReporting` does it by itself, a `catch` that shows a message calls `Log`. The [rules](Packages/Diagnostics/README.md) say what must stay out of it.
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

## TestFlight

The workflow "TestFlight" builds the app from `main`, signs it with an Apple Distribution certificate, and uploads it. Start it by hand in the Actions tab. No Mac is needed.

It needs a GitHub environment named `testflight` that only `main` may use, with these secrets:

| Secret | Holds |
| --- | --- |
| `APPLE_TEAM_ID` | Team ID of the developer account |
| `APP_STORE_CONNECT_KEY` | Whole content of the `.p8` file of a team key with the role Admin, first and last line included |
| `APP_STORE_CONNECT_KEY_ID` | Key ID of that key |
| `APP_STORE_CONNECT_ISSUER_ID` | Issuer ID of the team |
| `CLOUDKIT_MANAGEMENT_TOKEN` | Management token from the CloudKit Console |
| `IOS_DIST_CERT_P12_BASE64` | Apple Distribution certificate with its private key as `.p12`, base64 on one line |
| `IOS_DIST_CERT_PASSWORD` | Password of the `.p12` |

These must exist first:

- the iCloud container `iCloud.ch.orellbuehler.scribeline`
- the App ID `ch.orellbuehler.scribeline` with push notifications and iCloud, with CloudKit support and the container assigned to it
- the app in App Store Connect, with an internal group in TestFlight that gets new builds automatically

The archive is built without a signature and gets its entitlements afterwards. The export then signs it with the certificate and the profile "Scribeline App Store", which the workflow creates when it is missing or outdated. Do not switch to a certificate that Apple manages: App Store Connect rejected that signature with error 90035.

Builds from TestFlight use the production environment of CloudKit. The workflow imports `Config/CloudKit.ckdb` into the development environment. After the first run, and whenever that file has changed, deploy it in the [CloudKit Console](https://icloud.developer.apple.com/) under "Deploy Schema Changes", or the new records and fields do not sync.
