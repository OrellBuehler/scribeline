// swift-tools-version: 6.2

import PackageDescription

let package = Package(
  name: "PlansFeature",
  defaultLocalization: "en",
  platforms: [.iOS(.v26), .macOS(.v26)],
  dependencies: [
    .package(path: "../ScribelineCore"),
    .package(url: "https://github.com/pointfreeco/sqlite-data", from: "1.9.0"),
  ],
  targets: [
    .target(
      name: "PlanData",
      dependencies: ["ScribelineCore", .product(name: "SQLiteData", package: "sqlite-data")]
    ),
    .testTarget(name: "PlanDataTests", dependencies: ["PlanData"]),
  ]
)

#if !os(Linux)
  package.products.append(.library(name: "PlansFeature", targets: ["PlansFeature"]))
  package.dependencies.append(.package(path: "../ScribelineUI"))
  package.targets += [
    .target(
      name: "PlansFeature",
      dependencies: ["PlanData", "ScribelineUI"],
      resources: [.process("Resources")]
    ),
    .testTarget(name: "PlansFeatureTests", dependencies: ["PlansFeature"]),
  ]
#endif
