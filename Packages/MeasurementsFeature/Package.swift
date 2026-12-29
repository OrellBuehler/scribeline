// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "MeasurementsFeature",
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "MeasurementInput", targets: ["MeasurementInput"]),
    ],
    targets: [
        .target(name: "MeasurementInput"),
        .testTarget(name: "MeasurementInputTests", dependencies: ["MeasurementInput"]),
    ]
)
