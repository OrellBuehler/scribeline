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
            Button("Delete", systemImage: "trash") { deleting = overview.project }
              .tint(.red)
            Button("Bring back", systemImage: "tray.and.arrow.up") { bringBack(overview.project) }
          }
      }
    }
    .scrollContentBackground(.hidden)
    .background(.canvas)
    .overlay {
      if archived.isEmpty, !$overviews.isLoading {
        ContentUnavailableView(
          "The archive is empty",
          systemImage: "archivebox",
          description: Text("Archived projects keep their photos, measurements and plans.")
        )
      }
    }
    .navigationTitle("Archive")
    .deletesProject($deleting)
  }

  private func bringBack(_ project: Project) {
    withErrorReporting {
      try database.write { try Project.setArchived(nil, id: project.id, in: $0) }
    }
  }
}
