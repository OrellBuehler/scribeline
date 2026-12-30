import ScribelineStore
import ScribelineUI
import SwiftUI

struct ArchiveView: View {
  @Fetch(ProjectOverviews(), animation: .default) private var overviews: [ProjectOverview] = []
  @Dependency(\.defaultDatabase) private var database
  @State private var deleting: Project?

  private var archived: [ProjectOverview] { overviews.archived }

  var body: some View {
    List {
      ForEach(archived) { overview in
        NavigationLink(value: overview.project) { ProjectRow(overview: overview) }
          .listRowBackground(Color.surface)
          .swipeActions {
            Button(localized("Delete"), systemImage: "trash") { deleting = overview.project }
              .tint(.red)
            Button(localized("Bring back"), systemImage: "tray.and.arrow.up") { bringBack(overview.project) }
          }
      }
    }
    .scrollContentBackground(.hidden)
    .background(.canvas)
    .overlay {
      if archived.isEmpty, !$overviews.isLoading {
        ContentUnavailableView(
          localized("The archive is empty"),
          systemImage: "archivebox",
          description: Text(localized("Archived projects keep their photos, measurements and plans."))
        )
      }
    }
    .navigationTitle(localized("Archive"))
    .deletesProject($deleting)
  }

  private func bringBack(_ project: Project) {
    withErrorReporting {
      try database.write { try Project.setArchived(nil, id: project.id, in: $0) }
    }
  }
}
