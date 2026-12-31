// swift-tools-version: 6.2
import PackageDescription

let package = Package(
  name: "ModelsFeature",
  defaultLocalization: "en",
  platforms: [.iOS(.v26)],
  products: [
    .library(name: "ModelsFeature", targets: ["ModelsFeature"])
  ],
  dependencies: [
    .package(path: "../Diagnostics"),
    .package(path: "../ScribelineStore"),
    .package(path: "../ScribelineUI"),
  ],
  targets: [
    .target(
      name: "ModelsFeature",
      dependencies: ["Diagnostics", "ScribelineStore", "ScribelineUI"],
      resources: [.process("Resources")]
    ),
    .testTarget(name: "ModelsFeatureTests", dependencies: ["ModelsFeature"]),
  ]
)
