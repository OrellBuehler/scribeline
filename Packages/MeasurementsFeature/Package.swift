// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MeasurementsFeature",
    defaultLocalization: "en",
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "MeasurementsFeature", targets: ["MeasurementsFeature"]),
    ],
    dependencies: [
        .package(path: "../ScribelineUI"),
    ],
    targets: [
        .target(name: "MeasurementInput"),
        .target(
            name: "MeasurementsFeature",
            dependencies: ["MeasurementInput", "ScribelineUI"],
            resources: [.process("Resources")]
        ),
        .testTarget(name: "MeasurementInputTests", dependencies: ["MeasurementInput"]),
        .testTarget(name: "MeasurementsFeatureTests", dependencies: ["MeasurementsFeature"]),
    ]
)
