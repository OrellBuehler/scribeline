import QuickLook
import ScribelineStore
import ScribelineUI
import SwiftUI

struct PhotoGrid: View {
  let photos: [Photo]

  @Dependency(\.defaultDatabase) private var database
  @State private var deleting: Photo?
  @State private var preview: URL?
  @State private var previews: [URL] = []

  var body: some View {
    LazyVGrid(columns: [GridItem(.adaptive(minimum: 100), spacing: Space.s)], spacing: Space.s) {
      ForEach(photos) { photo in
        Button {
          Task { await show(photo) }
        } label: {
          StoredImage(id: photo.fileID)
            .aspectRatio(1, contentMode: .fit)
            .clipShape(.rect(cornerRadius: Radius.control, style: .continuous))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .contextMenu {
          Button(resultTitle(of: photo), systemImage: photo.showsResult ? "star.slash" : "star") { toggleResult(photo) }
          Button(localized("Delete photo"), systemImage: "trash", role: .destructive) { deleting = photo }
        }
        .accessibilityLabel(localized("Photo from \(photo.takenAt.formatted(date: .long, time: .shortened))"))
        .accessibilityAction(named: resultTitle(of: photo)) { toggleResult(photo) }
        .accessibilityAction(named: localized("Delete photo")) { deleting = photo }
      }
    }
    .quickLookPreview($preview, in: previews)
    .alert(
      localized("Delete this photo?"),
      isPresented: Binding { deleting != nil } set: { if !$0 { deleting = nil } },
      presenting: deleting
    ) { photo in
      Button(localized("Delete photo"), role: .destructive) {
        withErrorReporting {
          try database.write { try Photo.find(photo.id).delete().execute($0) }
        }
      }
      Button(localized("Cancel"), role: .cancel) {}
    } message: { photo in
      if photo.depthFileID != nil {
        Text(localized("Its estimates go too. Lengths you measured with a tape or a laser stay."))
      }
    }
  }

  private func resultTitle(of photo: Photo) -> String {
    photo.showsResult ? localized("Remove from finished work") : localized("Show as finished work")
  }

  private func toggleResult(_ photo: Photo) {
    withErrorReporting {
      try database.write { try Photo.setShowsResult(!photo.showsResult, id: photo.id, in: $0) }
    }
  }

  private func show(_ photo: Photo) async {
    var urls: [Photo.ID: URL] = [:]
    for photo in photos {
      urls[photo.id] = try? await database.fileURL(for: photo.fileID)
    }
    previews = photos.compactMap { urls[$0.id] }
    preview = urls[photo.id]
  }
}

struct StoredImage: View {
  let id: StoredFile.ID
  var maximumPixelSize = 480

  @Dependency(\.defaultDatabase) private var database
  @State private var image: UIImage?
  @State private var isMissing = false

  var body: some View {
    Color.sunken
      .overlay {
        if let image {
          Image(uiImage: image)
            .resizable()
            .scaledToFill()
        } else if isMissing {
          Image(systemName: "icloud.and.arrow.down")
            .foregroundStyle(.inkSecondary)
        }
      }
      .clipped()
      .task(id: id) {
        while !Task.isCancelled {
          image = await storedImage(id, maximumPixelSize: maximumPixelSize, in: database)
          isMissing = image == nil
          if !isMissing { return }
          try? await Task.sleep(for: .seconds(5))
        }
      }
  }
}
