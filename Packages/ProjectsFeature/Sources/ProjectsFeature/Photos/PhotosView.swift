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
        section(localized("Finished work"), photos: contents.resultPhotos)
        section(localized("Project photos"), photos: contents.otherPhotos.filter { !$0.showsResult })
        ForEach(contents.checklist.steps) { step in
          section(step.title, photos: (contents.photos[step.id] ?? []).filter { !$0.showsResult })
        }
      }
      .padding(Space.l)
    }
    .background(.canvas)
    .overlay {
      if contents.project != nil, contents.allPhotos.isEmpty {
        ContentUnavailableView(
          localized("No photos yet"),
          systemImage: "camera",
          description: Text(localized("Photos you add here or in a step are kept with the project."))
        )
      }
    }
    .navigationTitle(localized("Photos"))
    .mainActionBar {
      if let project = contents.project {
        AddPhotoButton(
          title: contents.checklist.isComplete ? localized("Add photos of the finished work") : localized("Add photos"),
          place: PhotoPlace(projectID: project.id, showsResult: contents.checklist.isComplete)
        )
      }
    }
  }

  @ViewBuilder private func section(_ title: String, photos: [Photo]) -> some View {
    if !photos.isEmpty {
      VStack(alignment: .leading, spacing: Space.m) {
        Text(title)
          .font(.headline)
          .foregroundStyle(.ink)
          .accessibilityAddTraits(.isHeader)
        PhotoGrid(photos: photos)
      }
    }
  }
}
