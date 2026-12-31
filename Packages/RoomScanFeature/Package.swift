// swift-tools-version: 6.2

import PackageDescription

let package = Package(
  name: "RoomScanFeature",
  defaultLocalization: "en",
  platforms: [.iOS(.v26)],
  products: [
    .library(name: "RoomScanFeature", targets: ["RoomScanFeature"])
  ],
  dependencies: [
    .package(path: "../Diagnostics"),
    .package(path: "../ScribelineStore"),
    .package(path: "../ScribelineUI"),
  ],
  targets: [
    .target(
      name: "RoomPlanning",
      dependencies: ["ScribelineStore"],
      resources: [.process("Resources")]
    ),
    .target(
      name: "RoomScanFeature",
      dependencies: ["Diagnostics", "RoomPlanning", "ScribelineStore", "ScribelineUI"],
      resources: [.process("Resources")]
    ),
    .testTarget(name: "RoomPlanningTests", dependencies: ["RoomPlanning"]),
    .testTarget(name: "RoomScanFeatureTests", dependencies: ["RoomScanFeature", "RoomPlanning"]),
  ]
)
