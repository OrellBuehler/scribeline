import QuickLookThumbnailing
import ScribelineUI
import SwiftUI

struct ModelThumbnail: View {
  let file: URL?

  @Environment(\.displayScale) private var displayScale
  @State private var image: UIImage?

  var body: some View {
    Color.sunken
      .aspectRatio(1, contentMode: .fit)
      .overlay {
        if let image {
          Image(uiImage: image)
            .resizable()
            .scaledToFit()
        } else {
          Image(systemName: "cube")
            .font(.largeTitle)
            .foregroundStyle(.mark)
        }
      }
      .clipShape(.rect(cornerRadius: Radius.control, style: .continuous))
      .accessibilityHidden(true)
      .task(id: file) {
        guard let file else { return }
        let request = QLThumbnailGenerator.Request(
          fileAt: file,
          size: CGSize(width: 240, height: 240),
          scale: displayScale,
          representationTypes: .thumbnail
        )
        image = try? await QLThumbnailGenerator.shared.generateBestRepresentation(for: request).uiImage
      }
  }
}
