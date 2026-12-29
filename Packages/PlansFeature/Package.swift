// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "PlansFeature",
    platforms: [.iOS(.v26)],
    products: [
        .library(name: "PlanGeometry", targets: ["PlanGeometry"])
    ],
    targets: [
        .target(name: "PlanGeometry"),
        .testTarget(name: "PlanGeometryTests", dependencies: ["PlanGeometry"])
    ]
)

#if !os(Linux)
package.products.append(.library(name: "PlansFeature", targets: ["PlansFeature"]))
package.targets += [
    .target(name: "PlansFeature", dependencies: ["PlanGeometry"]),
    .testTarget(name: "PlansFeatureTests", dependencies: ["PlansFeature"])
]
#endif
