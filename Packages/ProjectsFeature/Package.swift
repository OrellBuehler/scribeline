// swift-tools-version: 6.2

import PackageDescription

let package = Package(
  name: "ProjectsFeature",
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
      dependencies: ["ScribelineCore", "ScribelineStore", "ScribelineUI"]
    ),
    .testTarget(name: "ProjectsFeatureTests", dependencies: ["ProjectsFeature"]),
  ]
)
