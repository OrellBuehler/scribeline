import Diagnostics
import PhotosUI
import ScribelineStore
import ScribelineUI
import SwiftUI

struct AddPhotoButton: View {
  let title: String
  let place: PhotoPlace

  @Dependency(\.defaultDatabase) private var database
  @State private var picked: [PhotosPickerItem] = []
  @State private var isPicking = false
  @State private var isTakingPhoto = false
  @State private var isAdding = false
  @State private var hasFailed = false

  var body: some View {
    Group {
      if CameraView.isAvailable {
        Menu {
          Button(localized("Take a photo"), systemImage: "camera") { isTakingPhoto = true }
          Button(localized("Choose photos"), systemImage: "photo.on.rectangle") { isPicking = true }
        } label: {
          label
        }
        .menuStyle(.button)
      } else {
        Button { isPicking = true } label: { label }
      }
    }
    .disabled(isAdding)
    .photosPicker(isPresented: $isPicking, selection: $picked, maxSelectionCount: 10, matching: .images)
    .onChange(of: picked) { _, items in
      guard !items.isEmpty else { return }
      picked = []
      Task { await add(items) }
    }
    .fullScreenCover(isPresented: $isTakingPhoto) {
      CameraView { image in
        Task { await add(image) }
      }
      .ignoresSafeArea()
    }
    .alert(localized("Some photos could not be added"), isPresented: $hasFailed) {
      Button(localized("OK")) {}
    } message: {
      Text(localized("Try again, or pick another photo."))
    }
  }

  private var label: some View {
    Label(title, systemImage: "camera")
  }

  private func add(_ items: [PhotosPickerItem]) async {
    isAdding = true
    defer { isAdding = false }
    var photos: [PreparedPhoto] = []
    for item in items {
      if let data = try? await item.loadTransferable(type: Data.self), let photo = await PreparedPhoto.prepare(data) {
        photos.append(photo)
      }
    }
    await save(photos)
    if photos.count < items.count {
      Log.photos.error("\(items.count - photos.count) of \(items.count) photos can't be read")
      hasFailed = true
    }
  }

  private func add(_ image: UIImage) async {
    isAdding = true
    defer { isAdding = false }
    guard let data = image.jpegData(compressionQuality: 0.95), let photo = await PreparedPhoto.prepare(data) else {
      Log.photos.error("the photo from the camera can't be read")
      hasFailed = true
      return
    }
    await save([photo])
  }

  private func save(_ photos: [PreparedPhoto]) async {
    do {
      try await database.write { [place] in try Photo.add(photos, to: place, in: $0) }
    } catch {
      reportIssue(error)
      hasFailed = true
    }
  }
}
