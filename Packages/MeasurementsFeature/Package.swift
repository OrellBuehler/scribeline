// swift-tools-version: 6.2

import PackageDescription

let package = Package(
  name: "MeasurementsFeature",
  defaultLocalization: "en",
  platforms: [.iOS(.v26)],
  products: [
    .library(name: "MeasurementsFeature", targets: ["MeasurementsFeature"])
  ],
  dependencies: [
    .package(path: "../ScribelineStore"),
    .package(path: "../ScribelineUI"),
  ],
  targets: [
    .target(name: "MeasurementInput", dependencies: ["ScribelineStore"]),
    .target(
      name: "MeasurementsFeature",
      dependencies: ["MeasurementInput", "ScribelineStore", "ScribelineUI"],
      resources: [.process("Resources")]
    ),
    .testTarget(name: "MeasurementInputTests", dependencies: ["MeasurementInput"]),
    .testTarget(name: "MeasurementsFeatureTests", dependencies: ["MeasurementsFeature"]),
  ]
)
