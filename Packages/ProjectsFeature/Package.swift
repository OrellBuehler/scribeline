// swift-tools-version: 6.2

import PackageDescription

let package = Package(
  name: "ProjectsFeature",
  defaultLocalization: "en",
  platforms: [.iOS(.v26)],
  products: [
    .library(name: "ProjectsFeature", targets: ["ProjectsFeature"])
  ],
  dependencies: [
    .package(path: "../ScribelineCore"),
    .package(path: "../ScribelineStore"),
    .package(path: "../ScribelineUI"),
  ],
  targets: [
    .target(
      name: "ProjectsFeature",
      dependencies: ["ScribelineCore", "ScribelineStore", "ScribelineUI"],
      resources: [.process("Resources")]
    ),
    .testTarget(name: "ProjectsFeatureTests", dependencies: ["ProjectsFeature"]),
  ]
)
