import Diagnostics
import ExportData
import ScribelineStore
import ScribelineUI
import SwiftUI
import UniformTypeIdentifiers

extension View {
  public func importsProjects(isPicking: Binding<Bool>, onImport: @escaping (Project) -> Void) -> some View {
    modifier(ProjectImport(isPicking: isPicking, onImport: onImport))
  }
}

private struct ProjectImport: ViewModifier {
  struct Source: Identifiable {
    let id = UUID()
    let url: URL
  }

  @Binding var isPicking: Bool
  let onImport: (Project) -> Void
  @State private var source: Source?
  @State private var imported: Project?
  @State private var opening: Task<Void, Never>?

  func body(content: Content) -> some View {
    content
      .fileImporter(isPresented: $isPicking, allowedContentTypes: [.zip]) { result in
        if case .success(let url) = result { open(url) }
      }
      .onOpenURL(perform: open)
      .sheet(item: $source, onDismiss: openImported) { source in
        ImportView(source: source.url) { imported = $0 }
      }
  }

  private func open(_ url: URL) {
    guard url.isFileURL else { return }
    opening?.cancel()
    opening = Task {
      while isPresenting, !Task.isCancelled { try? await Task.sleep(for: .milliseconds(300)) }
      guard !Task.isCancelled else { return }
      imported = nil
      source = Source(url: url)
    }
  }

  private var isPresenting: Bool {
    UIApplication.shared.connectedScenes.contains {
      ($0 as? UIWindowScene)?.keyWindow?.rootViewController?.presentedViewController != nil
    }
  }

  private func openImported() {
    guard let project = imported else { return }
    imported = nil
    onImport(project)
  }
}

struct ImportView: View {
  let source: URL
  let onImport: (Project) -> Void
  @Dependency(\.defaultDatabase) private var database
  @Environment(\.dismiss) private var dismiss
  @State private var shared: SharedProject?
  @State private var isImporting = false
  @State private var progress = 0.0
  @State private var error: (any Error)?

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(spacing: Space.l) {
          if let error { ImportProblem(error: error) }
          if let shared {
            if isImporting {
              ProgressCard(
                title: shared.manifest.project.name,
                label: Text("Adding photos, scans, plans and models", bundle: .module),
                value: progress
              )
            } else {
              ImportContents(shared: shared)
            }
          } else if error == nil {
            ProgressView()
              .controlSize(.large)
              .padding(Space.xl)
          }
        }
        .padding(Space.l)
      }
      .background(.canvas)
      .navigationTitle(Text("Import project", bundle: .module))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(role: .close) { dismiss() }
        }
      }
      .mainActionBar {
        Button { isImporting = true } label: { Text("Import", bundle: .module) }
          .disabled(shared == nil || isImporting)
      }
    }
    .presentationDetents([.medium, .large])
    .interactiveDismissDisabled(isImporting)
    .task { await read() }
    .task(id: isImporting) {
      if isImporting { await run() }
    }
    .onDisappear { try? FileManager.default.removeItem(at: importFolder) }
  }

  private func read() async {
    do {
      shared = try await SharedProject.open(copy(of: source))
    } catch {
      guard !Task.isCancelled else { return }
      Log.export.error("ZIP can't be opened", error)
      self.error = error
    }
  }

  private func run() async {
    guard let shared else { return }
    error = nil
    progress = 0
    do {
      let project = try await database.importProject(shared) { value in
        Task { @MainActor in progress = value }
      }
      Log.export.info("ZIP imported, \(shared.byteCount) bytes, \(shared.missingFileCount) files missing")
      guard !Task.isCancelled else { return }
      onImport(project)
      dismiss()
    } catch {
      if !Task.isCancelled {
        Log.export.error("ZIP not imported", error)
        self.error = error
      }
      isImporting = false
    }
  }
}

struct ImportContents: View {
  let shared: SharedProject

  var body: some View {
    ContentsCard(title: shared.manifest.project.name, byteCount: shared.byteCount, manifest: shared.manifest)
    if shared.missingFileCount > 0 {
      Callout(
        .note,
        title: String(localized: "Some files are missing", bundle: .module),
        message: String(
          localized: "Not everything is in this ZIP, for example files that were still in iCloud. The project is imported without them.",
          bundle: .module
        )
      )
    }
    Text("This becomes a new project. Your other projects stay as they are.", bundle: .module)
      .font(.footnote)
      .foregroundStyle(.inkSecondary)
      .frame(maxWidth: .infinity, alignment: .leading)
  }
}

struct ImportProblem: View {
  let error: any Error

  var body: some View {
    switch error as? ImportError {
    case .notAProject:
      Callout(
        .note,
        title: String(localized: "This isn’t a Scribeline project", bundle: .module),
        message: String(localized: "Choose a ZIP that was made with “Export as ZIP” in Scribeline.", bundle: .module)
      )
    case .madeByNewerVersion:
      Callout(
        .note,
        title: String(localized: "This ZIP needs a newer Scribeline", bundle: .module),
        message: String(localized: "Update the app in the App Store, then open the ZIP again.", bundle: .module)
      )
    case .damaged:
      Callout(
        .note,
        title: String(localized: "The ZIP is damaged", bundle: .module),
        message: String(localized: "Nothing was imported. Ask for the project to be exported and sent again.", bundle: .module)
      )
    case .notEnoughSpace:
      Callout(
        .note,
        title: String(localized: "Not enough space", bundle: .module),
        message: String(localized: "Nothing was imported. Free up some space on this iPhone and try again.", bundle: .module)
      )
    case nil:
      Callout(
        .note,
        title: String(localized: "The ZIP couldn’t be imported", bundle: .module),
        message: error.localizedDescription
      )
    }
  }
}

private let importFolder = URL.temporaryDirectory.appending(path: "Imports", directoryHint: .isDirectory)

@concurrent
private func copy(of source: URL) async throws -> URL {
  let isScoped = source.startAccessingSecurityScopedResource()
  defer { if isScoped { source.stopAccessingSecurityScopedResource() } }
  try? FileManager.default.removeItem(at: importFolder)
  try FileManager.default.createDirectory(at: importFolder, withIntermediateDirectories: true)
  let copy = importFolder.appending(path: "\(UUID()).zip", directoryHint: .notDirectory)

  var coordinationError: NSError?
  var result: Result<Void, any Error> = .success(())
  NSFileCoordinator().coordinate(readingItemAt: source, error: &coordinationError) { url in
    result = Result { try FileManager.default.copyItem(at: url, to: copy) }
  }
  if let coordinationError { throw coordinationError }
  try result.get()

  let inbox = URL.documentsDirectory.appending(path: "Inbox", directoryHint: .isDirectory).resolvingSymlinksInPath()
  if source.deletingLastPathComponent().resolvingSymlinksInPath().path() == inbox.path() {
    try? FileManager.default.removeItem(at: source)
  }
  return copy
}
