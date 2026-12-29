import ScribelineStore
import ScribelineUI
import SwiftUI

struct PhotosView: View {
  @Fetch private var contents: ProjectContents.Value

  init(projectID: Project.ID) {
    _contents = Fetch(
      wrappedValue: ProjectContents.Value(),
      ProjectContents(projectID: projectID),
      animation: .default
    )
  }

  var body: some View {
    ScrollView {
      LazyVStack(alignment: .leading, spacing: Space.xl) {
        ForEach(contents.checklist.steps) { step in
          if let photos = contents.photos[step.id] {
            section(step.title, photos: photos)
          }
        }
        if !contents.otherPhotos.isEmpty {
          section("Other photos", photos: contents.otherPhotos)
        }
      }
      .padding(Space.l)
    }
    .background(.canvas)
    .overlay {
      if contents.project != nil, contents.photoCount == 0 {
        ContentUnavailableView(
          "No photos yet",
          systemImage: "camera",
          description: Text("Open a step and add photos of your work there.")
        )
      }
    }
    .navigationTitle("Photos")
  }

  private func section(_ title: String, photos: [Photo]) -> some View {
    VStack(alignment: .leading, spacing: Space.m) {
      Text(title)
        .font(.headline)
        .foregroundStyle(.ink)
        .accessibilityAddTraits(.isHeader)
      PhotoGrid(photos: photos)
    }
  }
}
