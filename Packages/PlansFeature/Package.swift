// swift-tools-version: 6.2

import PackageDescription

let package = Package(
  name: "PlansFeature",
  defaultLocalization: "en",
  platforms: [.iOS(.v26), .macOS(.v26)],
  dependencies: [
    .package(path: "../ScribelineStore")
  ],
  targets: [
    .target(name: "PlanData", dependencies: ["ScribelineStore"]),
    .testTarget(name: "PlanDataTests", dependencies: ["PlanData"]),
  ]
)

#if !os(Linux)
  package.products.append(.library(name: "PlansFeature", targets: ["PlansFeature"]))
  package.dependencies += [.package(path: "../Diagnostics"), .package(path: "../ScribelineUI")]
  package.targets += [
    .target(
      name: "PlansFeature",
      dependencies: ["Diagnostics", "PlanData", "ScribelineUI"],
      resources: [.process("Resources")]
    ),
    .testTarget(name: "PlansFeatureTests", dependencies: ["PlansFeature"]),
  ]
#endif
