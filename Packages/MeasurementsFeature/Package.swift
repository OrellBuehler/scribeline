// swift-tools-version: 6.2

import PackageDescription

let package = Package(
  name: "MeasurementsFeature",
  defaultLocalization: "en",
  platforms: [.iOS(.v26)],
  dependencies: [
    .package(path: "../Diagnostics"),
    .package(path: "../ScribelineStore"),
  ],
  targets: [
    .target(name: "MeasurementInput", dependencies: ["Diagnostics", "ScribelineStore"]),
    .testTarget(name: "MeasurementInputTests", dependencies: ["MeasurementInput"]),
  ]
)

#if !os(Linux)
  package.products.append(.library(name: "MeasurementsFeature", targets: ["MeasurementsFeature"]))
  package.dependencies.append(.package(path: "../ScribelineUI"))
  package.targets += [
    .target(
      name: "MeasurementsFeature",
      dependencies: ["Diagnostics", "MeasurementInput", "ScribelineStore", "ScribelineUI"],
      resources: [.process("Resources")]
    ),
    .testTarget(name: "MeasurementsFeatureTests", dependencies: ["MeasurementsFeature", "ScribelineUI"]),
  ]
#endif
