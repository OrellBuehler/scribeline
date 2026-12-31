import Diagnostics
import ExportData
import ScribelineStore
import ScribelineUI
import SwiftUI

public struct ExportView: View {
  private let project: Project
  @Dependency(\.defaultDatabase) private var database
  @Environment(\.dismiss) private var dismiss
  @State private var progress = 0.0
  @State private var result: Result<ExportedProject, any Error>?
  @State private var attempt = 0

  public init(project: Project) {
    self.project = project
  }

  public var body: some View {
    NavigationStack {
      ScrollView {
        VStack(spacing: Space.l) {
          switch result {
          case nil:
            ProgressCard(
              title: project.name,
              label: Text("Packing photos, scans, plans and models", bundle: .module),
              value: progress
            )
          case .success(let export): ExportContents(export: export)
          case .failure(let error):
            Callout(
              .note,
              title: String(localized: "The ZIP couldn’t be made", bundle: .module),
              message: error.localizedDescription
            )
          }
        }
        .padding(Space.l)
      }
      .background(.canvas)
      .navigationTitle(Text("Export as ZIP", bundle: .module))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(role: .close) { dismiss() }
        }
      }
      .mainActionBar { mainAction }
    }
    .presentationDetents([.medium, .large])
    .task(id: attempt) { await pack() }
  }

  @ViewBuilder private var mainAction: some View {
    switch result {
    case nil:
      Button {} label: { Text("Share", bundle: .module) }
        .disabled(true)
    case .success(let export):
      ShareLink(item: export.url) { Text("Share", bundle: .module) }
    case .failure:
      Button { attempt += 1 } label: { Text("Try again", bundle: .module) }
    }
  }

  private func pack() async {
    result = nil
    progress = 0
    do {
      let export = try await database.exportProject(project.id) { value in
        Task { @MainActor in progress = value }
      }
      Log.export.info("ZIP made, \(export.byteCount) bytes, \(export.manifest.missingFileCount) files missing")
      result = .success(export)
    } catch {
      guard !Task.isCancelled else { return }
      Log.export.error("ZIP not made", error)
      result = .failure(error)
    }
  }
}

struct ExportContents: View {
  let export: ExportedProject

  var body: some View {
    ContentsCard(title: export.url.lastPathComponent, byteCount: export.byteCount, manifest: export.manifest)
    if export.manifest.missingFileCount > 0 {
      Callout(
        .note,
        title: String(localized: "Some files are still in iCloud", bundle: .module),
        message: String(
          localized: "They aren’t on this iPhone yet, so the ZIP doesn’t have them. Wait for the download and export again.",
          bundle: .module
        )
      )
    }
    Text("Photos, scans, plans and models are normal files. The file project.json holds everything else.", bundle: .module)
      .font(.footnote)
      .foregroundStyle(.inkSecondary)
      .frame(maxWidth: .infinity, alignment: .leading)
  }
}

#Preview(traits: .dependencies { try $0.bootstrapSampleDatabase() }) {
  ExportView(project: SampleData.floor)
}
