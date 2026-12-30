// swift-tools-version: 6.2

import PackageDescription

let package = Package(
  name: "ScribelineCore",
  platforms: [.iOS(.v26), .macOS(.v26)],
  products: [
    .library(name: "ScribelineCore", targets: ["ScribelineCore"])
  ],
  dependencies: [
    .package(url: "https://github.com/pointfreeco/swift-structured-queries", from: "0.35.0")
  ],
  targets: [
    .target(
      name: "ScribelineCore",
      dependencies: [
        .product(name: "StructuredQueries", package: "swift-structured-queries")
      ]
    ),
    .testTarget(name: "ScribelineCoreTests", dependencies: ["ScribelineCore"]),
  ]
)
