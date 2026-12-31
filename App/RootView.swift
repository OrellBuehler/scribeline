import Diagnostics
import FloorPlanner
import MeasurementsFeature
import ModelsFeature
import PlansFeature
import ProjectExport
import ProjectsFeature
import RoomScanFeature
import ScribelineStore
import ScribelineUI
import ShoppingFeature
import SwiftUI

struct RootView: View {
  @State private var path = NavigationPath()
  @State private var isShowingSettings = ProcessInfo.processInfo.arguments.contains("-settings")
  @State private var exporting: Project?
  @State private var isPickingZIP = false
  @Dependency(\.defaultDatabase) private var database

  var body: some View {
    NavigationStack(path: $path) {
      ProjectsView { project in
        ProjectLinks(project: project)
      } roomPlan: { shape in
        PlanThumbnail(shape).padding(Space.m)
      } menu: { project in
        Button("Export as ZIP", systemImage: "square.and.arrow.up") { exporting = project }
      } onCreate: { project in
        path.append(project)
      }
      .toolbar {
        ToolbarItem(placement: .topBarLeading) {
          Button("Settings", systemImage: "gearshape") { isShowingSettings = true }
        }
        ToolbarItem(placement: .topBarLeading) {
          Button("Import project", systemImage: "square.and.arrow.down") { isPickingZIP = true }
        }
      }
      .navigationDestination(for: Destination.self) { destination in
        view(for: destination).onAppear { Log.app.info("screen: \(destination)") }
      }
      .navigationDestination(for: Room.self) { room in
        RoomPlanScreen(roomID: room.id) { MeasureAgainView($0) }
          .onAppear { Log.app.info("screen: room(\(room.id))") }
      }
      .navigationDestination(for: StepMeasurement.self) { StepMeasurementView($0) }
    }
    .iCloudAlerts(isActive: !isShowingSettings)
    .sheet(isPresented: $isShowingSettings) { SettingsView().iCloudAlerts().tint(.ink) }
    .keepsRoomsInStep()
    .sheet(item: $exporting) { ExportView(project: $0) }
    .importsProjects(isPicking: $isPickingZIP) { path = NavigationPath([$0]) }
    .tint(.ink)
  }

  @ViewBuilder private func view(for destination: Destination) -> some View {
    switch destination {
    case .measurements(let projectID):
      MeasurementsView(projectID: projectID)
    case .shopping(let projectID):
      ShoppingListView(projectID: projectID)
    case .plans(let projectID):
      PlansView(projectID: projectID) { path.append(Destination.plan($0)) }
    case .plan(let planID):
      PlanViewer(planID: planID, onOpenStep: open)
    case .models(let projectID):
      ModelsLibraryView(projectID: projectID)
    case .floorPlanner(let roomID):
      FloorPlannerView(roomID: roomID) { edit(roomID) }
    }
  }

  private func open(_ stepID: Step.ID) {
    withErrorReporting {
      guard let step = try database.read({ try Step.find(stepID).fetchOne($0) }) else { return }
      path.append(step)
    }
  }

  private func edit(_ roomID: Room.ID) {
    withErrorReporting {
      guard let room = try database.read({ try Room.find(roomID).fetchOne($0) }) else { return }
      path.append(room)
    }
  }
}

enum Destination: Hashable {
  case measurements(Project.ID)
  case shopping(Project.ID)
  case plans(Project.ID)
  case plan(Plan.ID)
  case models(Project.ID)
  case floorPlanner(Room.ID)
}

private struct ProjectLinks: View {
  let project: Project
  @FetchAll private var rooms: [Room]

  init(project: Project) {
    self.project = project
    _rooms = FetchAll(Room.where { $0.projectID.eq(project.id) }.order(by: \.position))
  }

  var body: some View {
    NavigationLink(value: Destination.measurements(project.id)) {
      Label("Measurements", systemImage: "ruler")
    }
    NavigationLink(value: Destination.shopping(project.id)) {
      Label("Shopping list", systemImage: "cart")
    }
    NavigationLink(value: Destination.plans(project.id)) {
      Label("Plans", systemImage: "map")
    }
    NavigationLink(value: Destination.models(project.id)) {
      Label("3D models", systemImage: "cube")
    }
    if project.kind == .floor {
      ForEach(rooms) { room in
        NavigationLink(value: Destination.floorPlanner(room.id)) {
          Label(rooms.count == 1 ? "Floor planner" : "Floor planner, \(room.name)", systemImage: "rectangle.split.3x3")
        }
      }
    }
  }
}
