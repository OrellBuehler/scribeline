import Diagnostics
import ScribelineStore
import ScribelineUI
import SwiftUI

public struct ModelsLibraryView: View {
  let projectID: Project.ID
  @FetchAll private var models: [ModelAsset]
  @Dependency(\.defaultDatabase) private var database
  @State private var isPicking = false
  @State private var isLoading = false
  @State private var draft: ModelImportDraft?
  @State private var error: (any Error)?

  public init(projectID: Project.ID) {
    self.projectID = projectID
    _models = FetchAll(
      ModelAsset.where { $0.projectID.eq(projectID) }.order { $0.addedAt.desc() },
      animation: .default
    )
  }

  public var body: some View {
    ScrollView {
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: Space.m)], spacing: Space.m) {
        ForEach(models) { model in
          NavigationLink {
            ModelDetailView(model: model)
          } label: {
            ModelCard(model: model)
          }
          .buttonStyle(.plain)
        }
      }
      .padding(Space.l)
    }
    .background(.canvas)
    .overlay {
      if models.isEmpty {
        ContentUnavailableView {
          Label { Text("No 3D models yet", bundle: .module) } icon: { Image(systemName: "cube") }
        } description: {
          Text("Add a USDZ, OBJ or STL file and see it in your room at its real size.", bundle: .module)
        }
      }
    }
    .navigationTitle(Text("3D models", bundle: .module))
    .mainActionBar {
      Button { isPicking = true } label: {
        if isLoading {
          ProgressView().tint(.onAction)
        } else {
          Text("Add a model", bundle: .module)
        }
      }
      .disabled(isLoading)
    }
    .fileImporter(
      isPresented: $isPicking,
      allowedContentTypes: PickedModel.contentTypes,
      allowsMultipleSelection: true,
      onCompletion: open
    )
    .sheet(item: $draft) { draft in
      ModelImportView(draft: draft) { model in
        try await model.save(to: projectID, in: database)
      }
      .onDisappear { draft.picked.discard() }
    }
    .errorAlert($error)
  }

  private func open(_ result: Result<[URL], any Error>) {
    isLoading = true
    Task {
      defer { isLoading = false }
      do {
        let picked = try await PickedModel.copy(result.get())
        Log.models.info("picked a \(picked.model.pathExtension.lowercased()) file with \(picked.companions.count) more")
        do {
          draft = try await ModelImportDraft(picked)
        } catch {
          picked.discard()
          throw error
        }
      } catch {
        Log.models.error("model can't be read", error)
        self.error = error
      }
    }
  }
}

private struct ModelCard: View {
  let model: ModelAsset
  @Dependency(\.defaultDatabase) private var database
  @State private var file: URL?

  var body: some View {
    VStack(alignment: .leading, spacing: Space.s) {
      ModelThumbnail(file: file)
      VStack(alignment: .leading, spacing: 2) {
        Text(verbatim: model.name)
          .font(.headline)
          .lineLimit(1)
        Text(verbatim: ModelSize(model).formatted)
          .font(.footnote.monospacedDigit())
          .foregroundStyle(.inkSecondary)
      }
    }
    .foregroundStyle(.ink)
    .card(padding: Space.m)
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
    .task(id: model.usdzFileID) {
      guard let id = model.usdzFileID else { return }
      file = try? await database.fileURL(for: id)
    }
  }
}

#Preview(traits: .dependencies { try $0.bootstrapSampleDatabase() }) {
  NavigationStack {
    ModelsLibraryView(projectID: SampleData.wardrobe.id)
  }
}
