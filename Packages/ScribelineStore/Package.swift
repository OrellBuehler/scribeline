// swift-tools-version: 6.2

import PackageDescription

let package = Package(
  name: "ScribelineStore",
  platforms: [.iOS(.v26), .macOS(.v26)],
  products: [
    .library(name: "ScribelineStore", targets: ["ScribelineStore"])
  ],
  dependencies: [
    .package(path: "../Diagnostics"),
    .package(path: "../ScribelineCore"),
    .package(url: "https://github.com/pointfreeco/sqlite-data", from: "1.13.0"),
    .package(url: "https://github.com/groue/GRDB.swift", from: "7.12.0"),
  ],
  targets: [
    .target(
      name: "ScribelineStore",
      dependencies: [
        "Diagnostics",
        "ScribelineCore",
        .product(name: "SQLiteData", package: "sqlite-data"),
        .product(name: "GRDB", package: "GRDB.swift"),
      ]
    ),
    .testTarget(name: "ScribelineStoreTests", dependencies: ["ScribelineStore"]),
  ]
)
