import RoomPlanning
import ScribelineStore
import ScribelineUI
import SwiftUI

struct RoomPhotos: View {
  let room: Room
  let measure: (MeasuredLength) -> AnyView

  @FetchAll private var photos: [Photo]
  @State private var isTaking = false
  @State private var opened: Photo?

  init(room: Room, measure: @escaping (MeasuredLength) -> AnyView) {
    self.room = room
    self.measure = measure
    _photos = FetchAll(
      Photo.where { $0.roomID.eq(room.id) && $0.depthFileID.isNot(nil) }.order { $0.takenAt.desc() }
    )
  }

  var body: some View {
    if MeasuredPhotoScreen.isSupported || !photos.isEmpty {
      VStack(alignment: .leading, spacing: Space.m) {
        Text("Photos to measure in", bundle: .module)
          .font(.headline)
          .foregroundStyle(.inkSecondary)
          .accessibilityAddTraits(.isHeader)
        if photos.isEmpty {
          Text("Mark two points in a photo later and see about how far apart they are.", bundle: .module)
            .foregroundStyle(.ink)
        } else {
          ScrollView(.horizontal) {
            HStack(spacing: Space.s) {
              ForEach(photos) { photo in
                Button { opened = photo } label: { PhotoTile(photo: photo) }
                  .buttonStyle(.plain)
              }
            }
          }
        }
        if MeasuredPhotoScreen.isSupported {
          Button { isTaking = true } label: {
            Label { Text("Take a photo", bundle: .module) } icon: { Image(systemName: "camera") }
          }
          .buttonStyle(.sideAction)
        }
      }
      .card()
      .fullScreenCover(isPresented: $isTaking) { MeasuredPhotoScreen(room: room, measure: measure) }
      .fullScreenCover(item: $opened) { OpenedPhoto(photo: $0, measure: measure) }
    }
  }
}

private struct OpenedPhoto: View {
  let photo: Photo
  let measure: (MeasuredLength) -> AnyView
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      PhotoLengthsScreen(photoID: photo.id, measure: measure)
        .toolbar {
          ToolbarItem(placement: .confirmationAction) {
            Button { dismiss() } label: { Text("Done", bundle: .module) }
          }
        }
    }
  }
}

private struct PhotoTile: View {
  let photo: Photo

  @State private var image: UIImage?
  @Dependency(\.defaultDatabase) private var database

  var body: some View {
    Color.sunken
      .overlay {
        if let image {
          Image(uiImage: image)
            .resizable()
            .scaledToFill()
        }
      }
      .frame(width: 104, height: 104)
      .clipShape(.rect(cornerRadius: Radius.control))
      .contentShape(.rect)
      .accessibilityElement()
      .accessibilityLabel(Text(
        "Photo from \(photo.takenAt.formatted(date: .long, time: .shortened))", bundle: .module
      ))
      .task(id: photo.fileID) { await load() }
  }

  private func load() async {
    while !Task.isCancelled {
      image = await Self.load(photo.fileID, from: database)
      if image != nil { return }
      try? await Task.sleep(for: .seconds(5))
    }
  }

  @concurrent private static func load(_ id: StoredFile.ID, from database: any DatabaseReader) async -> UIImage? {
    guard let data = try? await database.read({ try StoredFile.data(for: id, in: $0) }) else { return nil }
    return PhotoImage.upright(data, maximumPixelSize: 360).map { UIImage(cgImage: $0) } ?? UIImage()
  }
}
