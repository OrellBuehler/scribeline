// swift-tools-version: 6.2

import PackageDescription

let package = Package(
  name: "FloorPlanner",
  defaultLocalization: "en",
  platforms: [.iOS(.v26)],
  products: [
    .library(name: "FloorPlanner", targets: ["FloorPlanner"])
  ],
  dependencies: [
    .package(path: "../ScribelineCore"),
    .package(path: "../ScribelineStore"),
    .package(path: "../ScribelineUI"),
  ],
  targets: [
    .target(
      name: "FloorPlanner",
      dependencies: [
        "ScribelineCore",
        "ScribelineStore",
        .product(name: "ScribelineUI", package: "ScribelineUI", condition: .when(platforms: [.iOS])),
      ],
      resources: [.process("Resources")]
    ),
    .testTarget(name: "FloorPlannerTests", dependencies: ["FloorPlanner"]),
  ]
)
