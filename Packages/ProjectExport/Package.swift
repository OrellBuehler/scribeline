// swift-tools-version: 6.2

import PackageDescription

let package = Package(
  name: "ProjectExport",
  defaultLocalization: "en",
  platforms: [.iOS(.v26)],
  dependencies: [
    .package(path: "../ScribelineStore"),
    .package(url: "https://github.com/weichsel/ZIPFoundation", from: "0.9.21"),
  ],
  targets: [
    .target(name: "ExportData", dependencies: ["ScribelineStore", "ZIPFoundation"]),
    .testTarget(name: "ExportDataTests", dependencies: ["ExportData"], resources: [.copy("Fixtures")]),
  ]
)

#if !os(Linux)
  package.products.append(.library(name: "ProjectExport", targets: ["ProjectExport"]))
  package.dependencies += [.package(path: "../Diagnostics"), .package(path: "../ScribelineUI")]
  package.targets += [
    .target(
      name: "ProjectExport",
      dependencies: ["Diagnostics", "ExportData", "ScribelineStore", "ScribelineUI"],
      resources: [.process("Resources")]
    ),
    .testTarget(name: "ProjectExportTests", dependencies: ["ProjectExport"]),
  ]
#endif
