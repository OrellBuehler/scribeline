import ModelsFeature
import ScribelineStore
import SwiftUI

struct RootView: View {
  @FetchAll(Project.order { $0.createdAt.desc() }) private var projects

  var body: some View {
    if let screen = UserDefaults.standard.string(forKey: "models") {
      ModelsShowcase(screen: screen)
    } else {
      list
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
