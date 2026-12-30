import ScribelineUI
import SwiftUI

struct ModelThumbnail: View {
  let file: URL?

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
        image = try? await ModelPicture.make(of: file)
      }
  }
}
