import QuickLook
import ScribelineStore
import ScribelineUI
import SwiftUI

struct ProjectView<Links: View, MenuItems: View>: View {
  let links: (Project) -> Links
  let menuItems: (Project) -> MenuItems

  @Fetch private var contents: ProjectContents.Value
  @Dependency(\.defaultDatabase) private var database
  @Environment(\.dismiss) private var dismiss
  @State private var isAddingStep = false
  @State private var isEditing = false
  @State private var isPreparingSummary = false
  @State private var deleting: Project?
  @State private var deletingRoom: Room?
  @State private var roomForm: RoomForm?
  @State private var summary: URL?

  init(
    projectID: Project.ID,
    @ViewBuilder links: @escaping (Project) -> Links,
    @ViewBuilder menuItems: @escaping (Project) -> MenuItems
  ) {
    self.links = links
    self.menuItems = menuItems
    _contents = Fetch(
      wrappedValue: ProjectContents.Value(),
      ProjectContents(projectID: projectID),
      animation: .default
    )
  }

  private var checklist: Checklist { contents.checklist }

  var body: some View {
    List {
      if let project = contents.project {
        progress
        if let current = checklist.current { currentStep(current) }
        result(of: project)
        overview(of: project)
        if !project.notes.isEmpty {
          Section(localized("Notes")) {
            Text(project.notes)
              .foregroundStyle(.ink)
          }
          .listRowBackground(Color.surface)
        }
      }
    }
    .listSectionSpacing(Space.l)
    .scrollContentBackground(.hidden)
    .background(.canvas)
    .navigationTitle(contents.project?.name ?? "")
    .toolbar {
      if let project = contents.project {
        ToolbarItem(placement: .primaryAction) { menu(for: project) }
      }
    }
    .mainActionBar {
      if contents.project != nil { mainAction }
    }
    .sheet(isPresented: $isAddingStep) {
      if let project = contents.project {
        StepEditor(projectID: project.id, step: nil, contents: contents)
      }
    }
    .sheet(isPresented: $isEditing) {
      if let project = contents.project { ProjectEditor(project: project) }
    }
    .quickLookPreview($summary)
    .deletesProject($deleting)
    .onChange(of: contents.project == nil) { _, isGone in
      if isGone {
        isAddingStep = false
        isEditing = false
        dismiss()
      }
    }
    .deletesRoom($deletingRoom)
    .editsRoom($roomForm)
  }

  private var progress: some View {
    Section {
    } header: {
      VStack(alignment: .leading, spacing: Space.m) {
        Text(checklist.progressText)
          .font(.body)
          .foregroundStyle(.inkSecondary)
        if !checklist.steps.isEmpty {
          ProgressLine(completed: checklist.completedCount, total: checklist.steps.count)
            .accessibilityHidden(true)
        }
      }
      .listRowInsets(EdgeInsets())
    }
  }

  private func currentStep(_ step: Step) -> some View {
    Section {
      NavigationLink(value: step) {
        VStack(alignment: .leading, spacing: Space.m) {
          Label {
            Text(localized("Current step"))
              .foregroundStyle(.laserText)
          } icon: {
            StepMarker(.current)
              .accessibilityHidden(true)
          }
          .font(.subheadline.weight(.semibold))
          HStack(alignment: .bottom, spacing: Space.m) {
            VStack(alignment: .leading, spacing: 2) {
              Text(step.title)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.ink)
              if let item = contents.onlyMeasurement(of: step) {
                Text(item.label)
                  .font(.subheadline)
                  .foregroundStyle(.inkSecondary)
              }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if let item = contents.onlyMeasurement(of: step), let measurement = contents.measurement(for: item) {
              DimensionText(DimensionValue(measurement), size: .large)
                .layoutPriority(1)
            }
          }
        }
        .padding(.vertical, Space.s)
      }
      .navigationLinkIndicatorVisibility(.hidden)
    }
    .listRowBackground(Color.surface)
  }

  @ViewBuilder private func result(of project: Project) -> some View {
    if let cover = contents.resultPhotos.first {
      Section {
        NavigationLink(value: PhotoList(projectID: project.id)) {
          StoredImage(id: cover.fileID, maximumPixelSize: 1200)
            .frame(height: 220)
        }
        .accessibilityLabel(localized("Photos of the finished work"))
        .navigationLinkIndicatorVisibility(.hidden)
      }
      .listRowInsets(EdgeInsets())
    } else if checklist.isComplete {
      Section {
        NavigationLink(value: PhotoList(projectID: project.id)) {
          Label(localized("Add photos of the finished work"), systemImage: "camera")
        }
      }
      .foregroundStyle(.ink)
      .listRowBackground(Color.surface)
    }
  }

  private func overview(of project: Project) -> some View {
    Section {
      NavigationLink(value: StepList(projectID: project.id)) {
        LabeledContent {
          Text(localized("\(checklist.completedCount) of \(checklist.steps.count)"))
            .monospacedDigit()
        } label: {
          Label(localized("Steps"), systemImage: "checklist")
        }
      }
      ForEach(contents.rooms) { room in
        NavigationLink(value: room) {
          Label(room.name, systemImage: "square.split.bottomrightquarter")
        }
        .swipeActions {
          Button(localized("Delete"), systemImage: "trash") { deletingRoom = room }
            .tint(.red)
          Button(localized("Rename"), systemImage: "pencil") { roomForm = RoomForm(room: room, projectID: project.id) }
        }
      }
      if contents.rooms.isEmpty {
        Button(localized("Add a room"), systemImage: "plus") { roomForm = RoomForm(room: nil, projectID: project.id) }
      }
      links(project)
      NavigationLink(value: PhotoList(projectID: project.id)) {
        LabeledContent {
          Text(contents.allPhotos.count, format: .number)
            .monospacedDigit()
        } label: {
          Label(localized("Photos"), systemImage: "camera")
        }
      }
    }
    .foregroundStyle(.ink)
    .listRowBackground(Color.surface)
  }

  @ViewBuilder private var mainAction: some View {
    if let current = checklist.current {
      NavigationLink(value: current) {
        Text(checklist.completedCount == 0 ? localized("Start") : localized("Continue"))
      }
    } else if checklist.steps.isEmpty {
      Button(localized("Add the first step")) { isAddingStep = true }
    } else {
      if let project = contents.project, project.archivedAt == nil {
        Button(localized("Move to the archive")) { setArchived(true, project) }
          .buttonStyle(.sideAction)
      }
      Button(localized("Show the summary"), action: showSummary)
        .disabled(isPreparingSummary)
    }
  }

  private func menu(for project: Project) -> some View {
    Menu(localized("More"), systemImage: "ellipsis") {
      Button(localized("Summary as PDF"), systemImage: "doc.richtext", action: showSummary)
        .disabled(isPreparingSummary)
      menuItems(project)
      Button(localized("Add a room"), systemImage: "plus") { roomForm = RoomForm(room: nil, projectID: project.id) }
      Button(localized("Edit name and notes"), systemImage: "pencil") { isEditing = true }
      if project.archivedAt == nil {
        Button(localized("Move to the archive"), systemImage: "archivebox") { setArchived(true, project) }
      } else {
        Button(localized("Bring back from the archive"), systemImage: "tray.and.arrow.up") { setArchived(false, project) }
      }
      Divider()
      Button(localized("Delete project"), systemImage: "trash", role: .destructive) { deleting = project }
    }
  }

  private func setArchived(_ isArchived: Bool, _ project: Project) {
    withErrorReporting {
      try database.write { try Project.setArchived(isArchived ? Date() : nil, id: project.id, in: $0) }
      if isArchived { dismiss() }
    }
  }

  private func showSummary() {
    isPreparingSummary = true
    Task {
      defer { isPreparingSummary = false }
      var images: [Photo.ID: UIImage] = [:]
      for photo in contents.allPhotos {
        images[photo.id] = await storedImage(photo.fileID, maximumPixelSize: 900, in: database)
      }
      withErrorReporting {
        summary = try ProjectSummary.write(contents, images: images)
      }
    }
  }
}
