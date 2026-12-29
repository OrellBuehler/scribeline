import SwiftUI
import Testing
@testable import ScribelineUI

@MainActor
struct GalleryRenderTests {
    struct Variant: Sendable {
        let name: String
        let scheme: ColorScheme
        let size: DynamicTypeSize
    }

    static let variants = [
        Variant(name: "light", scheme: .light, size: .large),
        Variant(name: "dark", scheme: .dark, size: .large),
        Variant(name: "large-text", scheme: .light, size: .accessibility2)
    ]

    @Test(arguments: variants)
    func render(variant: Variant) throws {
        let renderer = ImageRenderer(
            content: Gallery()
                .frame(width: 390)
                .environment(\.colorScheme, variant.scheme)
                .dynamicTypeSize(variant.size)
        )
        renderer.scale = 2
        let image = try #require(renderer.uiImage?.pngData())
        guard let folder = ProcessInfo.processInfo.environment["GALLERY_DIR"] else { return }
        try image.write(to: URL(filePath: folder).appending(path: "gallery-\(variant.name).png"))
    }
}
