import ScribelineStore
import ScribelineUI
import SwiftUI

public struct ProjectsView<Links: View, RoomPlan: View>: View {
  @Fetch(ProjectOverviews(), animation: .default) private var overviews: [ProjectOverview] = []
  @State private var isCreating = false
  @State private var created: Project?
  @State private var deleting: Project?

  private let links: (Project) -> Links
  private let roomPlan: (RoomShape) -> RoomPlan

  public init(
    @ViewBuilder links: @escaping (Project) -> Links,
    @ViewBuilder roomPlan: @escaping (RoomShape) -> RoomPlan
  ) {
    self.links = links
    self.roomPlan = roomPlan
  }

  public var body: some View {
    List {
      if let first = overviews.first {
        Section { row(first) { CurrentProjectCard(overview: first, roomPlan: roomPlan) } }
      }
      if overviews.count > 1 {
        Section("More projects") {
          ForEach(overviews.dropFirst()) { overview in
            row(overview) { ProjectRow(overview: overview) }
          }
        }
        .headerProminence(.increased)
      }
    }
    .scrollContentBackground(.hidden)
    .background(.canvas)
    .overlay {
      if overviews.isEmpty, !$overviews.isLoading {
        ContentUnavailableView {
          Label("No projects yet", systemImage: "ruler")
        } description: {
          Text("Pick a floor, a door or a built-in wardrobe and get every step in order.")
        } actions: {
          Button("New project") { isCreating = true }
            .buttonStyle(.mainAction)
        }
      }
    }
    .navigationTitle("Projects")
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Button("New project", systemImage: "plus") { isCreating = true }
      }
    }
    .sheet(isPresented: $isCreating) {
      NewProjectView { created = $0 }
    }
    .deletesProject($deleting)
    .navigationDestination(item: $created) { ProjectView(projectID: $0.id, links: links) }
    .navigationDestination(for: Project.self) { ProjectView(projectID: $0.id, links: links) }
    .navigationDestination(for: StepList.self) { StepsView(projectID: $0.projectID) }
    .navigationDestination(for: PhotoList.self) { PhotosView(projectID: $0.projectID) }
    .navigationDestination(for: Step.self) { StepView(step: $0) }
  }

  private func row(_ overview: ProjectOverview, @ViewBuilder label: () -> some View) -> some View {
    NavigationLink(value: overview.project, label: label)
      .listRowBackground(Color.surface)
      .swipeActions {
        Button("Delete", systemImage: "trash") { deleting = overview.project }
          .tint(.red)
      }
  }
}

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
      if let shape = overview.roomShape {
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

private struct ProjectRow: View {
  let overview: ProjectOverview
  @ScaledMetric private var iconSize: CGFloat = 48

  var body: some View {
    HStack(spacing: Space.m) {
      Image(systemName: overview.project.kind.symbol)
        .font(.title3)
        .foregroundStyle(.ink)
        .frame(width: iconSize, height: iconSize)
        .background(.sunken, in: .rect(cornerRadius: Radius.control, style: .continuous))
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
      "Delete “\(project?.name ?? "")”?",
      isPresented: Binding { project != nil } set: { if !$0 { project = nil } },
      presenting: project
    ) { project in
      Button("Delete project", role: .destructive) {
        withErrorReporting {
          try database.write { try Project.find(project.id).delete().execute($0) }
        }
      }
      Button("Cancel", role: .cancel) {}
    } message: { _ in
      Text("Everything in it is deleted too, on all your devices: rooms, steps, measurements, photos, plans and models.")
    }
  }
}
