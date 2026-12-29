import PaperKit
import PlanData
import ScribelineStore
import ScribelineUI
import SwiftUI

public struct PlanViewer: View {
  @State private var model: PlanViewerModel
  @State private var loaded: LoadedPage?
  @State private var loadError: PlanFileError?
  @State private var markup: RenderedMarkup?
  @State private var isRenaming = false
  @State private var isConfirmingDelete = false
  @State private var title = ""
  @Dependency(\.defaultDatabase) private var database
  @Environment(\.dismiss) private var dismiss
  @Environment(\.scenePhase) private var scenePhase
  private let focusedStepID: Step.ID?
  private let onOpenStep: ((Step.ID) -> Void)?

  private struct LoadedPage {
    let page: PlanPage
    let preview: CGImage?
  }

  public init(planID: Plan.ID, focusedStepID: Step.ID? = nil, onOpenStep: ((Step.ID) -> Void)? = nil) {
    _model = State(wrappedValue: PlanViewerModel(planID: planID))
    self.focusedStepID = focusedStepID
    self.onOpenStep = onOpenStep
  }

  public var body: some View {
    content
      .background(.canvas)
      .navigationTitle(model.contents.plan?.title ?? "")
      .navigationBarTitleDisplayMode(.inline)
      .navigationBarBackButtonHidden(model.mode != .browse)
      .toolbar { toolbar }
      .task(id: model.contents.file) { await load() }
      .task(id: model.contents.markup) { await renderMarkup() }
      .onChange(of: scenePhase) {
        if scenePhase != .active { model.saveMarkup() }
      }
      .onDisappear { model.saveMarkup() }
      .sensoryFeedback(.impact, trigger: model.placedPoints)
      .alert(
        Text("Something went wrong", bundle: .module),
        isPresented: Binding {
          model.problem != nil
        } set: {
          if !$0 { model.problem = nil }
        },
        presenting: model.problem
      ) { _ in
      } message: { problem in
        Text(verbatim: problem)
      }
      .alert(Text("Rename plan", bundle: .module), isPresented: $isRenaming) {
        TextField(text: $title) { Text("Title", bundle: .module) }
        Button {
          model.rename(to: title)
        } label: {
          Text("Save", bundle: .module)
        }
        Button(role: .cancel) {
        } label: {
          Text("Cancel", bundle: .module)
        }
      }
      .alert(
        Text("Rename measurement", bundle: .module),
        isPresented: Binding {
          model.distanceToRename != nil
        } set: {
          if !$0 { model.distanceToRename = nil }
        },
        presenting: model.distanceToRename
      ) { distance in
        TextField(text: $title) { Text("Name", bundle: .module) }
        Button {
          model.renameMeasurement(distance.id, to: title)
        } label: {
          Text("Save", bundle: .module)
        }
        Button(role: .cancel) {
        } label: {
          Text("Cancel", bundle: .module)
        }
      }
      .onChange(of: model.distanceToRename) { title = model.distanceToRename?.name ?? title }
      .confirmationDialog(
        Text("Delete this plan?", bundle: .module),
        isPresented: $isConfirmingDelete,
        titleVisibility: .visible
      ) {
        Button(role: .destructive) {
          if model.deletePlan() { dismiss() }
        } label: {
          Text("Delete plan", bundle: .module)
        }
      } message: {
        Text("Its markup and pins are deleted too. Measurements stay in the project.", bundle: .module)
      }
  }

  @ViewBuilder private var content: some View {
    if let loaded {
      workspace(loaded)
    } else if let loadError {
      ContentUnavailableView {
        Label {
          Text("Plan cannot be opened", bundle: .module)
        } icon: {
          Image(systemName: "doc.questionmark")
        }
      } description: {
        Text(verbatim: loadError.message)
      }
    } else {
      ProgressView()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
  }

  private func workspace(_ loaded: LoadedPage) -> some View {
    ZStack {
      if model.mode == .markup, let editedMarkup = model.editedMarkup {
        MarkupEditor(
          page: loaded.page,
          preview: loaded.preview,
          markup: editedMarkup,
          camera: model.camera,
          onChange: model.markupChanged
        )
      } else {
        PlanCanvas(
          page: loaded.page,
          preview: loaded.preview,
          markup: markup,
          camera: model.camera,
          focus: focus
        )
        overlay
      }
    }
    .ignoresSafeArea()
    .mainActionBar {
      switch model.mode {
      case .browse: browseBar(loaded.page)
      case .scale: ScalePanel(model: model)
      case .measure: MeasurePanel(model: model)
      case .pin: PinPanel(model: model)
      case .markup: EmptyView()
      }
    }
  }

  private var overlay: some View {
    PlanOverlay(
      camera: model.camera,
      distances: model.mode == .scale ? [] : model.contents.distances,
      pins: model.mode == .scale ? [] : model.contents.markers,
      references: model.references,
      draft: model.overlayDraft,
      showsCrosshair: model.mode.usesCrosshair,
      isInteractive: model.mode == .browse
    ) { distance in
      DistanceMenu(distance: distance, model: model)
    } pinMenu: { pin in
      if let onOpenStep {
        Button {
          onOpenStep(pin.stepID)
        } label: {
          Label {
            Text("Open step", bundle: .module)
          } icon: {
            Image(systemName: "checklist")
          }
        }
      }
      Button(role: .destructive) {
        model.removePin(pin.id)
      } label: {
        Label {
          Text("Remove pin", bundle: .module)
        } icon: {
          Image(systemName: "mappin.slash")
        }
      }
    }
  }

  private func browseBar(_ page: PlanPage) -> some View {
    HStack(spacing: Space.m) {
      RoundTool(symbol: "pencil.tip.crop.circle", label: Text("Mark up", bundle: .module)) {
        model.startMarkup(on: page)
      }
      if model.contents.scale == nil {
        Button {
          model.start(.scale)
        } label: {
          Text("Set scale", bundle: .module)
        }
      } else {
        Button {
          model.start(.measure)
        } label: {
          Text("Measure", bundle: .module)
        }
      }
      RoundTool(symbol: "mappin.and.ellipse", label: Text("Pin a step", bundle: .module)) {
        model.start(.pin)
      }
    }
  }

  @ToolbarContentBuilder private var toolbar: some ToolbarContent {
    switch model.mode {
    case .browse:
      ToolbarItem(placement: .topBarTrailing) {
        Menu {
          Button {
            title = model.contents.plan?.title ?? ""
            isRenaming = true
          } label: {
            Label {
              Text("Rename", bundle: .module)
            } icon: {
              Image(systemName: "pencil")
            }
          }
          if model.contents.scale != nil {
            Button {
              model.start(.scale)
            } label: {
              Label {
                Text("Set scale again", bundle: .module)
              } icon: {
                Image(systemName: "ruler")
              }
            }
          }
          Button(role: .destructive) {
            isConfirmingDelete = true
          } label: {
            Label {
              Text("Delete plan", bundle: .module)
            } icon: {
              Image(systemName: "trash")
            }
          }
        } label: {
          Label {
            Text("More", bundle: .module)
          } icon: {
            Image(systemName: "ellipsis")
          }
        }
      }
    case .scale, .measure, .pin:
      ToolbarItem(placement: .cancellationAction) {
        Button(role: .close) { model.finish() }
      }
    case .markup:
      ToolbarItem(placement: .confirmationAction) {
        Button(role: .confirm) {
          Task { await model.finishMarkup() }
        }
      }
    }
  }

  private var focus: PagePoint? {
    focusedStepID.flatMap { id in model.contents.pins.first { $0.stepID == id }?.point }
  }

  private func load() async {
    guard loaded == nil, let plan = model.contents.plan, let file = model.contents.file else { return }
    do {
      let page = try await PlanPage.load(from: database.fileURL(for: file.id), pageIndex: plan.pageIndex)
      let preview = await page.preview(maxPixel: 1600)
      loaded = LoadedPage(page: page, preview: preview)
      loadError = nil
    } catch {
      loadError = error as? PlanFileError ?? .unreadable
    }
  }

  private func renderMarkup() async {
    guard let data = model.contents.markup?.data else {
      markup = nil
      return
    }
    let rendered = await RenderedMarkup.render(data)
    if !Task.isCancelled { markup = rendered }
  }
}

private struct RoundTool: View {
  let symbol: String
  let label: Text
  let action: () -> Void

  var body: some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(.title2)
        .foregroundStyle(.ink)
        .frame(width: TouchTarget.minimum, height: TouchTarget.minimum)
    }
    .buttonStyle(.glass)
    .buttonBorderShape(.circle)
    .accessibilityLabel(label)
  }
}

private struct DistanceMenu: View {
  let distance: PlanDistance
  let model: PlanViewerModel

  var body: some View {
    Button {
      model.distanceToRename = distance
    } label: {
      Label {
        Text("Rename", bundle: .module)
      } icon: {
        Image(systemName: "pencil")
      }
    }
    Button(role: .destructive) {
      model.deleteMeasurement(distance.id)
    } label: {
      Label {
        Text("Delete measurement", bundle: .module)
      } icon: {
        Image(systemName: "trash")
      }
    }
  }
}

extension PlanFileError {
  var message: String {
    switch self {
    case .unreadable:
      String(localized: "The file is not a PDF or an image that can be read.", bundle: .module)
    case .passwordProtected:
      String(
        localized: "The PDF is protected with a password. Save a copy without one and add it again.", bundle: .module)
    }
  }
}
