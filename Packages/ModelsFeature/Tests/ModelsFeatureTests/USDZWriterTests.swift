import Foundation
import ScribelineStore
import Testing
@testable import ModelsFeature

struct USDZWriterTests {
  @Test func alignsEveryFileInThePackage() throws {
    let folder = try BoxFiles.folder()
    let obj = folder.appending(path: "square.obj")
    let mtl = folder.appending(path: "square.mtl")
    let png = folder.appending(path: "oak.png")
    try Data("v 0 0 0\nv 1 0 0\nv 1 1 0\nvt 0 0\nvt 1 0\nvt 1 1\nusemtl oak\nf 1/1 2/2 3/3\n".utf8).write(to: obj)
    try Data("newmtl oak\nmap_Kd oak.png\n".utf8).write(to: mtl)
    try Data("image".utf8).write(to: png)
    let usdz = folder.appending(path: "square.usdz")
    let geometry = try ModelGeometry(contentsOf: obj, companions: [mtl, png])
    try USDZWriter.write(geometry, unit: .meters, upAxis: .y, to: usdz)

    let data = try Data(contentsOf: usdz)
    let scene = try #require(data.range(of: Data("#usda 1.0".utf8)))
    let image = try #require(data.range(of: Data("image".utf8), in: data.range(of: Data("textures/0.png".utf8), in: scene.upperBound..<data.endIndex).map { $0.upperBound..<data.endIndex }))
    #expect(scene.lowerBound % 64 == 0)
    #expect(image.lowerBound % 64 == 0)
  }
}
