import Diagnostics
import PhotosUI
import PlanData
import ScribelineStore
import ScribelineUI
import SwiftUI

public struct PlansView: View {
  private let projectID: Project.ID
  private let onOpen: (Plan.ID) -> Void
  @FetchAll private var plans: [Plan]
  @Dependency(\.defaultDatabase) private var database
  @State private var isChoosingFile = false
  @State private var isChoosingPhoto = false
  @State private var isScanning = false
  @State private var photos: [PhotosPickerItem] = []
  @State private var pagesToChoose: PlanFile?
  @State private var isImporting = false
  @State private var problem: String?

  public init(projectID: Project.ID, onOpen: @escaping (Plan.ID) -> Void) {
    self.projectID = projectID
    self.onOpen = onOpen
    _plans = FetchAll(Plan.where { $0.projectID.eq(projectID) }.order { ($0.createdAt, $0.pageIndex) })
  }

  public var body: some View {
    ScrollView {
      LazyVGrid(columns: [GridItem(.adaptive(minimum: 156), spacing: Space.l)], spacing: Space.l) {
        ForEach(plans) { plan in
          Button {
            onOpen(plan.id)
          } label: {
            PlanCard(plan: plan)
          }
          .buttonStyle(.plain)
        }
      }
      .padding(Space.l)
    }
    .background(.canvas)
    .overlay {
      if plans.isEmpty { emptyState }
    }
    .overlay {
      if isImporting { ProgressView().controlSize(.large) }
    }
    .navigationTitle(Text("Plans", bundle: .module))
    .toolbar {
      if !plans.isEmpty {
        ToolbarItem(placement: .primaryAction) {
          Menu {
            sources
          } label: {
            Label {
              Text("Add plan", bundle: .module)
            } icon: {
              Image(systemName: "plus")
            }
          }
        }
      }
    }
    .disabled(isImporting)
    .fileImporter(isPresented: $isChoosingFile, allowedContentTypes: [.pdf, .image]) { result in
      importFiles { [try await PlanFile.copy(from: result.get())] }
    }
    .photosPicker(isPresented: $isChoosingPhoto, selection: $photos, matching: .images)
    .onChange(of: photos) {
      guard !photos.isEmpty else { return }
      let chosen = photos
      photos = []
      importFiles {
        try await PlanImport.files(from: chosen, title: String(localized: "Photo of a plan", bundle: .module))
      }
    }
    .fullScreenCover(isPresented: $isScanning) {
      DocumentCamera { result in
        isScanning = false
        importFiles {
          try await PlanImport.files(
            from: result.get(),
            title: String(localized: "Scanned plan", bundle: .module)
          )
        }
      }
      .ignoresSafeArea()
    }
    .sheet(item: $pagesToChoose) { file in
      PagePicker(file: file) { pages in
        pagesToChoose = nil
        perform { _ = try await add(pages, of: file) }
      }
    }
    .alert(
      Text("Plan was not added", bundle: .module),
      isPresented: Binding {
        problem != nil
      } set: {
        if !$0 { problem = nil }
      },
      presenting: problem
    ) { _ in
    } message: { problem in
      Text(verbatim: problem)
    }
  }

  private var emptyState: some View {
    ContentUnavailableView {
      Label {
        Text("No plans yet", bundle: .module)
      } icon: {
        Image(systemName: "map")
      }
    } description: {
      Text("Add the PDF from your architect or a photo of a paper plan.", bundle: .module)
    } actions: {
      Menu {
        sources
      } label: {
        Text("Add plan", bundle: .module)
      }
      .menuStyle(.button)
      .buttonStyle(.mainAction)
      .frame(maxWidth: 280)
    }
  }

  @ViewBuilder private var sources: some View {
    Button {
      isChoosingFile = true
    } label: {
      Label {
        Text("Choose file", bundle: .module)
      } icon: {
        Image(systemName: "folder")
      }
    }
    if DocumentCamera.isSupported {
      Button {
        isScanning = true
      } label: {
        Label {
          Text("Scan paper plan", bundle: .module)
        } icon: {
          Image(systemName: "document.viewfinder")
        }
      }
    }
    Button {
      isChoosingPhoto = true
    } label: {
      Label {
        Text("Choose photo", bundle: .module)
      } icon: {
        Image(systemName: "photo")
      }
    }
  }

  private func importFiles(_ open: @escaping () async throws -> [PlanFile]) {
    perform {
      let files = try await open()
      pagesToChoose = files.first { $0.pageCount > 1 }
      var added: [Plan.ID] = []
      for file in files where file.pageCount == 1 {
        added += try await add([0], of: file)
      }
      if added.count == 1 { onOpen(added[0]) }
    }
  }

  private func perform(_ action: @escaping () async throws -> Void) {
    isImporting = true
    Task {
      defer { isImporting = false }
      do {
        try await action()
      } catch {
        Log.plans.error("import failed", error)
        problem = (error as? PlanFileError)?.message ?? error.localizedDescription
      }
    }
  }

  private func add(_ pages: [Int], of file: PlanFile) async throws -> [Plan.ID] {
    defer { file.discard() }
    let plans = try await PlanLibrary(projectID: projectID, database: database).add(file.newPlans(from: pages))
    Log.plans.info("imported \(pages.count) of \(file.pageCount) pages, \(file.kind)")
    return plans
  }
}

private struct PlanCard: View {
  let plan: Plan
  @Dependency(\.defaultDatabase) private var database
  @State private var thumbnail: CGImage?

  var body: some View {
    VStack(alignment: .leading, spacing: Space.s) {
      Rectangle()
        .fill(.white)
        .aspectRatio(4 / 3, contentMode: .fit)
        .overlay {
          if let thumbnail {
            Image(decorative: thumbnail, scale: 1)
              .resizable()
              .scaledToFit()
          }
        }
        .clipShape(.rect(cornerRadius: Radius.control, style: .continuous))
        .overlay {
          RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
            .strokeBorder(.hairline)
        }
      VStack(alignment: .leading, spacing: 2) {
        Text(verbatim: plan.title)
          .font(.headline)
          .foregroundStyle(.ink)
          .lineLimit(2)
        Group {
          if PlanScale(plan)?.status == .confirmed {
            Text("Scale confirmed", bundle: .module)
          } else {
            Text("No scale yet", bundle: .module)
          }
        }
        .font(.subheadline)
        .foregroundStyle(.inkSecondary)
      }
    }
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
    .task(id: plan.fileID) {
      thumbnail =
        try? await PlanPage
        .load(from: database.waitForFile(plan.fileID), pageIndex: plan.pageIndex, imageMaxPixel: 640)
        .preview(maxPixel: 640)
    }
  }
}
