import QuickLook
import ScribelineStore
import ScribelineUI
import SwiftUI

struct ProjectView<Links: View>: View {
  let links: (Project) -> Links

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

  init(projectID: Project.ID, @ViewBuilder links: @escaping (Project) -> Links) {
    self.links = links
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
        overview(of: project)
        if !project.notes.isEmpty {
          Section("Notes") {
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
      VStack(alignment: .leading, spacing: Space.m) {
        Text(checklist.progressText)
          .foregroundStyle(.inkSecondary)
        if !checklist.steps.isEmpty {
          ProgressLine(completed: checklist.completedCount, total: checklist.steps.count)
            .accessibilityHidden(true)
        }
      }
    }
    .listRowInsets(EdgeInsets())
    .listRowBackground(Color.clear)
  }

  private func currentStep(_ step: Step) -> some View {
    Section {
      NavigationLink(value: step) {
        VStack(alignment: .leading, spacing: Space.m) {
          Label {
            Text("Current step")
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

  private func overview(of project: Project) -> some View {
    Section {
      NavigationLink(value: StepList(projectID: project.id)) {
        LabeledContent {
          Text("\(checklist.completedCount) of \(checklist.steps.count)")
            .monospacedDigit()
        } label: {
          Label("Steps", systemImage: "checklist")
        }
      }
      ForEach(contents.rooms) { room in
        NavigationLink(value: room) {
          Label(room.name, systemImage: "square.split.bottomrightquarter")
        }
        .swipeActions {
          Button("Delete", systemImage: "trash") { deletingRoom = room }
            .tint(.red)
          Button("Rename", systemImage: "pencil") { roomForm = RoomForm(room: room, projectID: project.id) }
        }
      }
      if contents.rooms.isEmpty {
        Button("Add a room", systemImage: "plus") { roomForm = RoomForm(room: nil, projectID: project.id) }
      }
      links(project)
      NavigationLink(value: PhotoList(projectID: project.id)) {
        LabeledContent {
          Text("\(contents.photoCount)")
            .monospacedDigit()
        } label: {
          Label("Photos", systemImage: "camera")
        }
      }
    }
    .foregroundStyle(.ink)
    .listRowBackground(Color.surface)
  }

  @ViewBuilder private var mainAction: some View {
    if let current = checklist.current {
      NavigationLink(value: current) {
        Text(checklist.completedCount == 0 ? "Start" : "Continue")
      }
    } else if checklist.steps.isEmpty {
      Button("Add the first step") { isAddingStep = true }
    } else {
      Button("Show the summary", action: showSummary)
        .disabled(isPreparingSummary)
    }
  }

  private func menu(for project: Project) -> some View {
    Menu("More", systemImage: "ellipsis") {
      Button("Summary as PDF", systemImage: "doc.richtext", action: showSummary)
        .disabled(isPreparingSummary)
      Button("Add a room", systemImage: "plus") { roomForm = RoomForm(room: nil, projectID: project.id) }
      Button("Edit name and notes", systemImage: "pencil") { isEditing = true }
      Divider()
      Button("Delete project", systemImage: "trash", role: .destructive) { deleting = project }
    }
  }

  private func showSummary() {
    isPreparingSummary = true
    Task {
      defer { isPreparingSummary = false }
      var images: [Photo.ID: UIImage] = [:]
      for photo in contents.photos.values.joined() {
        images[photo.id] = await storedImage(photo.fileID, maximumPixelSize: 900, in: database)
      }
      withErrorReporting {
        summary = try ProjectSummary.write(contents, images: images)
      }
    }
  }
}
