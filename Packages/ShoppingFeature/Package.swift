// swift-tools-version: 6.2

import PackageDescription

let package = Package(
  name: "ShoppingFeature",
  defaultLocalization: "en",
  platforms: [.iOS(.v26)],
  products: [
    .library(name: "ShoppingFeature", targets: ["ShoppingFeature"])
  ],
  dependencies: [
    .package(path: "../Diagnostics"),
    .package(path: "../ScribelineCore"),
    .package(path: "../ScribelineStore"),
    .package(path: "../ScribelineUI"),
  ],
  targets: [
    .target(
      name: "ShoppingFeature",
      dependencies: [
        "Diagnostics",
        "ScribelineCore",
        "ScribelineStore",
        .product(name: "ScribelineUI", package: "ScribelineUI", condition: .when(platforms: [.iOS])),
      ],
      resources: [.process("Resources")]
    ),
    .testTarget(name: "ShoppingFeatureTests", dependencies: ["ShoppingFeature"]),
  ]
)
