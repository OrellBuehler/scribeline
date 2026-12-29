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

The app target only wires the packages together. Feature packages depend on Core, Store and UI, never on each other.

## Conventions

- Packages use `swift-tools-version: 6.2` and `platforms: [.iOS(.v26)]`, and name their library after the folder.
- Every package has at least one test. CI finds each folder in `Packages` by itself and tests it on an iPhone simulator.
- The simulator has no LiDAR and no Bluetooth, so logic that can be tested stays out of the capture and device code.
- No scans, plans or photos of private homes as test data. This repository is public.

## Tests

```sh
cd Packages/ScribelineCore && swift test
```
