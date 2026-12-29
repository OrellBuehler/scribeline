// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "ScribelineUI",
    defaultLocalization: "en",
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "ScribelineUI", targets: ["ScribelineUI"])
    ],
    targets: [
        .target(name: "ScribelineUI", resources: [.process("Resources")]),
        .testTarget(name: "ScribelineUITests", dependencies: ["ScribelineUI"])
    ]
)
