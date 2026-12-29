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
          case nil: packing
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

  private var packing: some View {
    VStack(alignment: .leading, spacing: Space.m) {
      Text(verbatim: project.name)
        .font(.title2.bold())
        .foregroundStyle(.ink)
      ProgressView(value: progress) {
        Text("Packing photos, scans, plans and models", bundle: .module)
          .foregroundStyle(.inkSecondary)
      }
    }
    .card()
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
      result = .success(export)
    } catch {
      if !Task.isCancelled { result = .failure(error) }
    }
  }
}

struct ExportContents: View {
  let export: ExportedProject

  private var manifest: ProjectManifest { export.manifest }
  private var scanCount: Int { manifest.rooms.count { $0.scanFileID != nil } }

  var body: some View {
    VStack(alignment: .leading, spacing: Space.l) {
      VStack(alignment: .leading, spacing: Space.xs) {
        Text(verbatim: export.url.lastPathComponent)
          .font(.title2.bold())
          .foregroundStyle(.ink)
        Text(Int64(export.byteCount), format: .byteCount(style: .file))
          .foregroundStyle(.inkSecondary)
      }
      row(Text("Photos", bundle: .module), count: manifest.photos.count)
      row(Text("Room scans", bundle: .module), count: scanCount)
      row(Text("Plans", bundle: .module), count: manifest.plans.count)
      row(Text("3D models", bundle: .module), count: manifest.models.count)
      row(Text("Measurements", bundle: .module), count: manifest.measurements.count)
      row(Text("Steps", bundle: .module), count: manifest.steps.count)
      row(Text("Shopping list", bundle: .module), count: manifest.purchases.count)
    }
    .card()
    if manifest.missingFileCount > 0 {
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

  @ViewBuilder private func row(_ label: Text, count: Int) -> some View {
    if count > 0 {
      LabeledContent {
        Text(count, format: .number).monospacedDigit()
      } label: {
        label
      }
      .foregroundStyle(.ink)
    }
  }
}

#Preview(traits: .dependencies { try $0.bootstrapSampleDatabase() }) {
  ExportView(project: SampleData.floor)
}
