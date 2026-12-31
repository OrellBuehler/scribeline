import Diagnostics
import RealityKit
import ScribelineStore
import ScribelineUI
import SwiftUI

struct ModelDetailView: View {
  @FetchOne private var model: ModelAsset
  @Dependency(\.defaultDatabase) private var database
  @Environment(\.dismiss) private var dismiss
  @State private var file: URL?
  @State private var preview: Entity?
  @State private var originals: [URL] = []
  @State private var isMissingOriginal = false
  @State private var problem: Problem?
  @State private var isPlacing = false
  @State private var isRenaming = false
  @State private var isDeleting = false
  @State private var isOpening = false
  @State private var draft: ModelImportDraft?
  @State private var name = ""
  @State private var error: (any Error)?

  private enum Problem {
    case notDownloaded, unreadable
  }

  init(model: ModelAsset) {
    _model = FetchOne(wrappedValue: model, ModelAsset.find(model.id))
  }

  var body: some View {
    ScrollView {
      VStack(spacing: Space.l) {
        Group {
          if let preview {
            ModelPreview(entity: preview, size: ModelSize(model))
              .id(ObjectIdentifier(preview))
          } else if let problem {
            ContentUnavailableView {
              Label {
                switch problem {
                case .notDownloaded: Text("Still on its way from iCloud", bundle: .module)
                case .unreadable: Text("This model couldn’t be opened.", bundle: .module)
                }
              } icon: {
                Image(systemName: "cube")
              }
            } actions: {
              Button { Task { await load() } } label: { Text("Try again", bundle: .module) }
            }
          } else {
            ProgressView()
          }
        }
        .frame(maxWidth: .infinity)
        .containerRelativeFrame(.vertical) { height, _ in max(280, height * 0.7) }

        VStack(spacing: 0) {
          if canChangeSize {
            Button { changeSize() } label: { sizeRow }
              .disabled(isOpening)
          } else {
            sizeRow
          }
          if let original = originals.first {
            Divider()
            ShareLink(items: originals) {
              InfoRow(icon: "doc", value: original.lastPathComponent, hasAction: true) {
                Text("Original file", bundle: .module)
              }
            }
          } else if isMissingOriginal {
            Divider()
            InfoRow(icon: "doc", value: String(localized: "Still on its way from iCloud", bundle: .module), hasAction: false) {
              Text("Original file", bundle: .module)
            }
          }
        }
        .buttonStyle(.plain)
        .card(padding: 0)
      }
      .padding(Space.l)
    }
    .scrollBounceBehavior(.basedOnSize)
    .background(.canvas)
    .navigationTitle(Text(verbatim: model.name))
    .toolbar {
      Menu {
        Button {
          name = model.name
          isRenaming = true
        } label: {
          Label { Text("Rename", bundle: .module) } icon: { Image(systemName: "pencil") }
        }
        Button(role: .destructive) { isDeleting = true } label: {
          Label { Text("Delete", bundle: .module) } icon: { Image(systemName: "trash") }
        }
      } label: {
        Label { Text("More", bundle: .module) } icon: { Image(systemName: "ellipsis") }
      }
    }
    .alert(Text("Rename", bundle: .module), isPresented: $isRenaming) {
      TextField(text: $name) { Text("Name", bundle: .module) }
      Button { rename() } label: { Text("Save", bundle: .module) }
      Button(role: .cancel) {} label: { Text("Cancel", bundle: .module) }
    }
    .confirmationDialog(
      Text("Delete this model and its original file?", bundle: .module),
      isPresented: $isDeleting,
      titleVisibility: .visible
    ) {
      Button(role: .destructive) { delete() } label: { Text("Delete", bundle: .module) }
    }
    #if !targetEnvironment(simulator)
    .mainActionBar {
      if RoomPlacementView.isSupported {
        Button { isPlacing = true } label: {
          Text("Place it in the room", bundle: .module)
        }
        .disabled(preview == nil)
      }
    }
    .fullScreenCover(isPresented: $isPlacing) {
      if let file {
        RoomPlacementView(name: model.name, size: ModelSize(model), file: file)
      }
    }
    #endif
    .sheet(item: $draft) { draft in
      ModelImportView(draft: draft) { try await $0.replace(model, in: database) }
        .onDisappear { draft.picked.discard() }
    }
    .errorAlert($error)
    .task(id: model.usdzFileID) { await load() }
  }

  private var canChangeSize: Bool {
    preview != nil && model.usdzFileID.map { !model.originalFileIDs.contains($0) } ?? false
  }

  private var sizeRow: some View {
    InfoRow(icon: "ruler", value: ModelSize(model).formatted, hasAction: canChangeSize) {
      Text("Real size", bundle: .module)
    }
  }

  private func changeSize() {
    isOpening = true
    Task {
      defer { isOpening = false }
      do {
        let picked = try await PickedModel.copy(model, from: database)
        do {
          let draft = try await ModelImportDraft(picked)
          draft.apply(model)
          self.draft = draft
        } catch {
          picked.discard()
          throw error
        }
      } catch {
        Log.models.error("original can't be opened", error)
        self.error = error
      }
    }
  }

  private func load() async {
    preview = nil
    problem = nil
    originals = []
    do {
      guard let id = model.usdzFileID, let file = try await database.fileURL(for: id) else {
        Log.models.warning("the file of a model is not on this iPhone yet")
        problem = .notDownloaded
        return
      }
      let entity = try await Entity(contentsOf: file)
      try Task.checkCancellation()
      self.file = file
      preview = entity
    } catch is CancellationError {
      return
    } catch {
      Log.models.error("model can't be shown", error)
      problem = .unreadable
      return
    }
    var originals: [URL] = []
    for id in model.originalFileIDs {
      guard let original = try? await database.fileURL(for: id) else { break }
      originals.append(original)
    }
    isMissingOriginal = originals.count < model.originalFileIDs.count
    self.originals = isMissingOriginal ? [] : originals
  }

  private func rename() {
    let id = model.id
    let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty else { return }
    Task {
      do {
        try await database.write { db in
          try ModelAsset.find(id).update { $0.name = name }.execute(db)
        }
      } catch {
        Log.models.error("model not renamed", error)
        self.error = error
      }
    }
  }

  private func delete() {
    let id = model.id
    Task {
      do {
        try await database.write { db in
          try ModelAsset.find(id).delete().execute(db)
        }
        dismiss()
      } catch {
        Log.models.error("model not deleted", error)
        self.error = error
      }
    }
  }
}

private struct InfoRow<Title: View>: View {
  let icon: String
  let value: String
  let hasAction: Bool
  @ViewBuilder let title: Title

  var body: some View {
    HStack(spacing: Space.m) {
      Image(systemName: icon)
        .foregroundStyle(.inkSecondary)
        .frame(width: 24)
        .accessibilityHidden(true)
      ViewThatFits(in: .horizontal) {
        HStack(spacing: Space.s) {
          title
          Spacer(minLength: Space.s)
          number.fixedSize()
        }
        VStack(alignment: .leading, spacing: 2) {
          title
          number
        }
        .frame(maxWidth: .infinity, alignment: .leading)
      }
      .foregroundStyle(.ink)
      if hasAction {
        Image(systemName: "chevron.right")
          .font(.footnote.weight(.semibold))
          .foregroundStyle(.mark)
          .accessibilityHidden(true)
      }
    }
    .padding(.horizontal, Space.l)
    .padding(.vertical, Space.s)
    .frame(minHeight: 52)
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
  }

  private var number: some View {
    Text(verbatim: value)
      .monospacedDigit()
      .foregroundStyle(.inkSecondary)
  }
}
