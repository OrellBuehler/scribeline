// swift-tools-version: 6.2

import PackageDescription

let package = Package(
    name: "PlansFeature",
    defaultLocalization: "en",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(name: "PlanGeometry", targets: ["PlanGeometry"])
    ],
    dependencies: [
        .package(path: "../ScribelineCore")
    ],
    targets: [
        .target(name: "PlanGeometry", dependencies: ["ScribelineCore"]),
        .testTarget(name: "PlanGeometryTests", dependencies: ["PlanGeometry"])
    ]
)
