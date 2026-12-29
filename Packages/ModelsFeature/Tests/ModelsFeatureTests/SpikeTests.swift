import Foundation
import ModelIO
import RealityKit
import Testing

private let corners: [SIMD3<Float>] = [
    [0, 0, 0], [100, 0, 0], [100, 200, 0], [0, 200, 0],
    [0, 0, 300], [100, 0, 300], [100, 200, 300], [0, 200, 300],
]
private let faces = [[0, 3, 2, 1], [4, 5, 6, 7], [0, 1, 5, 4], [1, 2, 6, 5], [2, 3, 7, 6], [3, 0, 4, 7]]

private func folder() throws -> URL {
    let url = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    return url
}

private func writeOBJ(in dir: URL) throws -> URL {
    var text = "mtllib box.mtl\no box\n"
    for c in corners { text += "v \(c.x) \(c.y) \(c.z)\n" }
    text += "usemtl red\n"
    for f in faces.prefix(3) { text += "f " + f.map { "\($0 + 1)" }.joined(separator: " ") + "\n" }
    text += "usemtl blue\n"
    for f in faces.suffix(3) { text += "f " + f.map { "\($0 + 1)" }.joined(separator: " ") + "\n" }
    let url = dir.appending(path: "box.obj")
    try text.write(to: url, atomically: true, encoding: .utf8)
    try "newmtl red\nKd 1 0 0\nnewmtl blue\nKd 0 0 1\n".write(to: dir.appending(path: "box.mtl"), atomically: true, encoding: .utf8)
    return url
}

private func triangles() -> [[SIMD3<Float>]] {
    faces.flatMap { [[corners[$0[0]], corners[$0[1]], corners[$0[2]]], [corners[$0[0]], corners[$0[2]], corners[$0[3]]]] }
}

private func writeBinarySTL(in dir: URL) throws -> URL {
    var data = Data(count: 80)
    let tris = triangles()
    withUnsafeBytes(of: UInt32(tris.count).littleEndian) { data.append(contentsOf: $0) }
    for t in tris {
        for v in [SIMD3<Float>.zero] + t {
            for f in [v.x, v.y, v.z] { withUnsafeBytes(of: f.bitPattern.littleEndian) { data.append(contentsOf: $0) } }
        }
        data.append(contentsOf: [0, 0])
    }
    let url = dir.appending(path: "box.stl")
    try data.write(to: url)
    return url
}

private func writeASCIISTL(in dir: URL) throws -> URL {
    var text = "solid box\n"
    for t in triangles() {
        text += "facet normal 0 0 0\nouter loop\n"
        for v in t { text += "vertex \(v.x) \(v.y) \(v.z)\n" }
        text += "endloop\nendfacet\n"
    }
    text += "endsolid box\n"
    let url = dir.appending(path: "ascii.stl")
    try text.write(to: url, atomically: true, encoding: .utf8)
    return url
}

@MainActor private var lines: [String] = []
@MainActor private func log(_ line: String) { lines.append(line) }

@MainActor
private func describe(_ entity: Entity, _ depth: Int = 0) {
    let pad = String(repeating: "  ", count: depth)
    log("\(pad)\(entity.name) scale=\(entity.scale) rot=\(entity.orientation)")
    if let model = entity.components[ModelComponent.self] {
        log("\(pad)  bounds=\(model.mesh.bounds.extents) materials=\(model.materials.map { "\(type(of: $0)) \(($0 as? PhysicallyBasedMaterial)?.baseColor.tint as Any)" })")
        for m in model.mesh.contents.models { for p in m.parts { log("\(pad)  part pos=\(p.positions.count) normals=\(p.normals?.count ?? -1) tris=\((p.triangleIndices?.count ?? 0) / 3) first normals=\(p.normals?.elements.prefix(4).map { "\($0)" } ?? [])") } }
    }
    for c in entity.children { describe(c, depth + 1) }
}

@MainActor
@Suite(.serialized)
struct SpikeTests {
@Test(arguments: ["obj", "stl", "ascii"])
func spike(kind: String) async throws {
    let dir = try folder()
    let source = kind == "obj" ? try writeOBJ(in: dir) : kind == "stl" ? try writeBinarySTL(in: dir) : try writeASCIISTL(in: dir)
    log("===== \(kind) canExport usdz=\(MDLAsset.canExportFileExtension("usdz")) usdc=\(MDLAsset.canExportFileExtension("usdc")) usda=\(MDLAsset.canExportFileExtension("usda"))")

    let asset = MDLAsset(url: source)
    asset.loadTextures()
    log("count=\(asset.count) up=\(asset.upAxis) box=\(asset.boundingBox.minBounds) \(asset.boundingBox.maxBounds)")
    let meshes = asset.childObjects(of: MDLMesh.self).compactMap { $0 as? MDLMesh }
    for mesh in meshes {
        log("mesh \(mesh.name) vertices=\(mesh.vertexCount) submeshes=\(mesh.submeshes?.count ?? 0) attrs=\(mesh.vertexDescriptor.attributes.compactMap { ($0 as? MDLVertexAttribute)?.name }.filter { !$0.isEmpty })")
    }

    let plain = dir.appending(path: "plain.usda")
    try asset.export(to: plain)
    log("---- plain usda\n" + String(try String(contentsOf: plain, encoding: .utf8).prefix(5000)))

    let scale: Float = 0.001
    let matrix = float4x4(columns: ([scale, 0, 0, 0], [0, 0, -scale, 0], [0, scale, 0, 0], [0, 0, 0, 1]))
    let root = MDLObject()
    root.name = "Model"
    root.transform = MDLTransform(matrix: matrix)
    for object in (0..<asset.count).map({ asset.object(at: $0) }) { root.addChild(object) }
    for mesh in meshes { mesh.addNormals(withAttributeNamed: MDLVertexAttributeNormal, creaseThreshold: 0.5) }
    let output = MDLAsset()
    output.add(root)
    output.upAxis = [0, 1, 0]
    let baked = dir.appending(path: "baked.usda")
    try output.export(to: baked)
    log("---- baked usda\n" + String(try String(contentsOf: baked, encoding: .utf8).prefix(1500)))
    let usdc = dir.appending(path: "baked.usdc")
    try output.export(to: usdc)
    let usdz = dir.appending(path: "baked.usdz")
    MDLUtility.convert(toUSDZ: usdc, writeTo: usdz)
    let direct = dir.appending(path: "direct.usdz")
    MDLUtility.convert(toUSDZ: source, writeTo: direct)
    for url in [plain, baked, usdz, direct] {
        do {
            let entity = try await Entity(contentsOf: url)
            log("---- \(url.lastPathComponent) visualBounds=\(entity.visualBounds(relativeTo: nil).extents) min=\(entity.visualBounds(relativeTo: nil).min)")
            describe(entity)
        } catch {
            log("---- \(url.lastPathComponent) FAILED \(error) exists=\(FileManager.default.fileExists(atPath: url.path))")
        }
    }
    guard let folder = ProcessInfo.processInfo.environment["GALLERY_DIR"] else { return }
    try lines.joined(separator: "\n").write(to: URL(filePath: folder).appending(path: "conversion-\(kind).txt"), atomically: true, encoding: .utf8)
    lines = []
}
}
