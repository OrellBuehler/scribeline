import Diagnostics
import ScribelineStore
import ScribelineUI
import SwiftUI

public struct ProjectsView<Links: View, RoomPlan: View, MenuItems: View>: View {
  @Fetch(ProjectOverviews(), animation: .default) private var overviews: [ProjectOverview] = []
  @State private var isCreating = false
  @State private var created: Project?
  @State private var deleting: Project?

  private let links: (Project) -> Links
  private let roomPlan: (RoomShape) -> RoomPlan
  private let menuItems: (Project) -> MenuItems
  private let onCreate: (Project) -> Void
  @Dependency(\.defaultDatabase) private var database

  public init(
    @ViewBuilder links: @escaping (Project) -> Links,
    @ViewBuilder roomPlan: @escaping (RoomShape) -> RoomPlan,
    @ViewBuilder menu: @escaping (Project) -> MenuItems,
    onCreate: @escaping (Project) -> Void
  ) {
    self.links = links
    self.roomPlan = roomPlan
    menuItems = menu
    self.onCreate = onCreate
  }

  private var openProjects: [ProjectOverview] { overviews.open }
  private var archivedCount: Int { overviews.count - openProjects.count }

  public var body: some View {
    List {
      if let first = openProjects.first {
        Section {
          row(first) { CurrentProjectCard(overview: first, roomPlan: roomPlan) }
            .navigationLinkIndicatorVisibility(.hidden)
        }
        if openProjects.count > 1 {
          Section(localized("More projects")) {
            ForEach(openProjects.dropFirst()) { overview in
              row(overview) { ProjectRow(overview: overview) }
            }
          }
          .headerProminence(.increased)
        }
        if archivedCount > 0 {
          Section {
            NavigationLink(value: ProjectArchive()) {
              LabeledContent {
                Text(archivedCount, format: .number)
                  .monospacedDigit()
              } label: {
                Label(localized("Archive"), systemImage: "archivebox")
              }
            }
            .foregroundStyle(.ink)
            .listRowBackground(Color.surface)
          }
        }
      }
    }
    .scrollContentBackground(.hidden)
    .background(.canvas)
    .overlay {
      if openProjects.isEmpty, !$overviews.isLoading {
        ContentUnavailableView {
          Label(archivedCount == 0 ? localized("No projects yet") : localized("No open projects"), systemImage: "ruler")
        } description: {
          Text(localized("Pick a floor, a door or a built-in wardrobe and get every step in order."))
        } actions: {
          Button(localized("New project")) { isCreating = true }
            .buttonStyle(.mainAction)
          if archivedCount > 0 {
            NavigationLink(localized("Open the archive"), value: ProjectArchive())
              .buttonStyle(.sideAction)
          }
        }
      }
    }
    .navigationTitle(localized("Projects"))
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Button(localized("New project"), systemImage: "plus") { isCreating = true }
      }
    }
    .sheet(isPresented: $isCreating, onDismiss: openCreated) {
      NewProjectView { created = $0 }
    }
    .deletesProject($deleting)
    .navigationDestination(for: Project.self) { ProjectView(projectID: $0.id, links: links, menuItems: menuItems) }
    .navigationDestination(for: ProjectArchive.self) { _ in ArchiveView() }
    .navigationDestination(for: StepList.self) { StepsView(projectID: $0.projectID) }
    .navigationDestination(for: PhotoList.self) { PhotosView(projectID: $0.projectID) }
    .navigationDestination(for: Step.self) { StepView(step: $0) }
  }

  private func openCreated() {
    guard let project = created else { return }
    created = nil
    onCreate(project)
  }

  private var archiveAction: String {
    String(localized: "Archive (verb)", defaultValue: "Archive", bundle: .module)
  }

  private func archive(_ project: Project) {
    withErrorReporting {
      try database.write { try Project.setArchived(Date(), id: project.id, in: $0) }
    }
  }

  private func row(_ overview: ProjectOverview, @ViewBuilder label: () -> some View) -> some View {
    NavigationLink(value: overview.project, label: label)
      .listRowBackground(Color.surface)
      .swipeActions {
        Button(localized("Delete"), systemImage: "trash") { deleting = overview.project }
          .tint(.red)
        if overview.status == .done {
          Button(archiveAction, systemImage: "archivebox") { archive(overview.project) }
        }
      }
  }
}

struct ProjectArchive: Hashable {}

struct StepList: Hashable {
  let projectID: Project.ID
}

struct PhotoList: Hashable {
  let projectID: Project.ID
}

private struct CurrentProjectCard<RoomPlan: View>: View {
  let overview: ProjectOverview
  let roomPlan: (RoomShape) -> RoomPlan

  var body: some View {
    VStack(alignment: .leading, spacing: Space.m) {
      if let coverID = overview.coverID {
        StoredImage(id: coverID, maximumPixelSize: 1200)
          .frame(height: 180)
          .clipShape(.rect(cornerRadius: Radius.control, style: .continuous))
          .accessibilityHidden(true)
      } else if let shape = overview.roomShape {
        roomPlan(shape)
          .frame(maxWidth: .infinity)
          .frame(height: 132)
          .background(.canvas, in: .rect(cornerRadius: Radius.control, style: .continuous))
      }
      VStack(alignment: .leading, spacing: Space.xs) {
        Text(overview.project.name)
          .font(.title2.bold())
          .foregroundStyle(.ink)
        Text(overview.checklist.progressText)
          .font(.subheadline)
          .foregroundStyle(.inkSecondary)
      }
      if !overview.checklist.steps.isEmpty {
        ProgressLine(completed: overview.checklist.completedCount, total: overview.checklist.steps.count)
      }
      if let current = overview.checklist.current {
        Divider()
        HStack(spacing: Space.m) {
          StepMarker(.current)
          Text(current.title)
            .font(.body.weight(.semibold))
            .foregroundStyle(.ink)
            .frame(maxWidth: .infinity, alignment: .leading)
          if let measurement = overview.currentMeasurement {
            DimensionText(DimensionValue(measurement), size: .large)
              .layoutPriority(1)
          }
        }
      }
    }
    .padding(.vertical, Space.s)
  }
}

struct ProjectRow: View {
  let overview: ProjectOverview
  @ScaledMetric private var iconSize: CGFloat = 48

  var body: some View {
    HStack(spacing: Space.m) {
      Group {
        if let coverID = overview.coverID {
          StoredImage(id: coverID)
        } else {
          Image(systemName: overview.project.kind.symbol)
            .font(.title3)
            .foregroundStyle(.ink)
        }
      }
      .frame(width: iconSize, height: iconSize)
      .background(.sunken)
      .clipShape(.rect(cornerRadius: Radius.control, style: .continuous))
      .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: Space.xs) {
        Text(overview.project.name)
          .font(.body.weight(.semibold))
          .foregroundStyle(.ink)
        Text(overview.checklist.progressText)
          .font(.subheadline)
          .foregroundStyle(.inkSecondary)
        if overview.checklist.completedCount > 0 {
          ProgressLine(completed: overview.checklist.completedCount, total: overview.checklist.steps.count)
            .accessibilityHidden(true)
        }
      }
    }
    .padding(.vertical, Space.xs)
  }
}

extension View {
  func deletesProject(_ project: Binding<Project?>) -> some View {
    modifier(DeleteProject(project: project))
  }
}

private struct DeleteProject: ViewModifier {
  @Binding var project: Project?
  @Dependency(\.defaultDatabase) private var database

  func body(content: Content) -> some View {
    content.alert(
      localized("Delete “\(project?.name ?? "")”?"),
      isPresented: Binding { project != nil } set: { if !$0 { project = nil } },
      presenting: project
    ) { project in
      Button(localized("Delete project"), role: .destructive) {
        withErrorReporting {
          try database.write { try Project.find(project.id).delete().execute($0) }
          Log.projects.info("project deleted")
        }
      }
      Button(localized("Cancel"), role: .cancel) {}
    } message: { _ in
      Text(localized("Everything in it is deleted too, on all your devices: rooms, steps, measurements, photos, plans and models."))
    }
  }
}
