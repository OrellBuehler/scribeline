import ModelsFeature
import ScribelineStore
import SwiftUI

struct RootView: View {
  @Environment(\.colorScheme) private var colorScheme
  @FetchAll(Project.order { $0.createdAt.desc() }) private var projects

  var body: some View {
    if !ProcessInfo.processInfo.arguments.contains("-sampleData") {
      ModelsShowcase(screen: "library")
    } else if colorScheme == .dark {
      ModelsShowcase(screen: "import")
    } else {
      ModelsShowcase(screen: "detail")
    }
  }

  private var list: some View {
    NavigationStack {
      List(projects) { project in
        Text(project.name)
      }
      .overlay {
        if projects.isEmpty {
          ContentUnavailableView("No projects yet", systemImage: "ruler")
        }
      }
      .navigationTitle("Projects")
    }
  }
}
