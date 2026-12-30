import Foundation
import ScribelineStore
import Testing
@testable import ModelsFeature

struct USDZWriterTests {
  @Test func writesPlacedShapesAndMaterials() throws {
    let folder = try BoxFiles.folder()
    let obj = folder.appending(path: "square.obj")
    let mtl = folder.appending(path: "square.mtl")
    let png = folder.appending(path: "oak.png")
    try Data("v 0 0 0\nv 1 0 0\nv 1 1 2\nvt 0 0\nvt 1 0\nvt 1 0.5\nusemtl oak\nf 1/1 2/2 3/3\nusemtl grey\nf 1 2 3\n".utf8).write(to: obj)
    try Data("newmtl oak\nmap_Kd oak.png\nnewmtl grey\nKd 0.5 0.5 0.5\nd 0.5\n".utf8).write(to: mtl)
    try Data("<pixels>".utf8).write(to: png)
    let usdz = folder.appending(path: "square.usdz")
    let geometry = try ModelGeometry(contentsOf: obj, companions: [mtl, png])
    try USDZWriter.write(geometry, unit: .feet, upAxis: .z, to: usdz)

    let data = try Data(contentsOf: usdz)
    let scene = try #require(data.range(of: Data("#usda 1.0".utf8)))
    let image = try #require(data.range(of: Data("<pixels>".utf8)))
    #expect(scene.lowerBound % 64 == 0)
    #expect(image.lowerBound % 64 == 0)

    let text = String(decoding: data[scene.lowerBound..<image.lowerBound], as: UTF8.self)
    #expect(text.contains("point3f[] points = [(0.0,0.0,-0.0),(0.3048,0.0,-0.0),(0.3048,0.6096,-0.3048)]"))
    #expect(text.contains("primvars:st = [(0.0,0.0),(1.0,0.0),(1.0,0.5)]"))
    #expect(text.contains("@textures/0.png@"))
    #expect(text.contains("diffuseColor = (0.214041,0.214041,0.214041)"))
    #expect(text.contains("opacity = 0.5"))
  }
}
