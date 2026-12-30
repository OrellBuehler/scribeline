import PaperKit
import PlanData
import ScribelineStore
import ScribelineUI
import SwiftUI

public struct PlanViewer: View {
  @State private var model: PlanViewerModel
  @State private var loaded: LoadedPage?
  @State private var loadError: PlanFileError?
  @State private var isWaitingForFile = false
  @State private var isRenaming = false
  @State private var isConfirmingDelete = false
  @State private var showsMeasurements = true
  @State private var showsPins = true
  @State private var showsMarkup = true
  @Dependency(\.defaultDatabase) private var database
  @Environment(\.scenePhase) private var scenePhase
  private let focusedStepID: Step.ID?
  private let onOpenStep: ((Step.ID) -> Void)?

  private struct LoadedPage {
    let page: PlanPage
    let preview: CGImage?
  }

  public init(planID: Plan.ID, focusedStepID: Step.ID? = nil, onOpenStep: ((Step.ID) -> Void)? = nil) {
    self.init(model: PlanViewerModel(planID: planID), focusedStepID: focusedStepID, onOpenStep: onOpenStep)
  }

  init(model: PlanViewerModel, focusedStepID: Step.ID? = nil, onOpenStep: ((Step.ID) -> Void)? = nil) {
    _model = State(wrappedValue: model)
    self.focusedStepID = focusedStepID
    self.onOpenStep = onOpenStep
  }

  public var body: some View {
    content
      .background(.canvas)
      .navigationTitle(model.contents.plan?.title ?? "")
      .navigationBarTitleDisplayMode(.inline)
      .navigationBarBackButtonHidden(model.mode != .browse)
      .toolbarColorScheme(model.mode == .markup ? .light : nil, for: .navigationBar)
      .toolbarBackgroundVisibility(model.mode == .markup ? .visible : .automatic, for: .navigationBar)
      .toolbar {
        if !model.contents.isMissing { toolbar }
      }
      .task(id: model.contents.file) { await load() }
      .task(id: model.mode == .markup ? nil : model.contents.markup) {
        if model.mode != .markup { await model.renderMarkup() }
      }
      .onChange(of: model.contents.isMissing) {
        if model.contents.isMissing { model.planWentMissing() }
      }
      .onChange(of: scenePhase) {
        if scenePhase != .active { model.saveMarkup() }
      }
      .onDisappear { model.saveMarkup() }
      .sensoryFeedback(.impact, trigger: model.placedPoints)
      .modifier(PlanDialogs(model: model, isRenaming: $isRenaming, isConfirmingDelete: $isConfirmingDelete))
  }

  @ViewBuilder private var content: some View {
    if model.hasDeletedPlan {
      Color.clear
    } else if model.contents.isMissing {
      ContentUnavailableView {
        Label {
          Text("This plan was deleted", bundle: .module)
        } icon: {
          Image(systemName: "doc.questionmark")
        }
      }
    } else if let loaded {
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
      ProgressView {
        if isWaitingForFile { Text("Waiting for the plan from iCloud", bundle: .module) }
      }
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
        .allowsHitTesting(!model.isFinishingMarkup)
      } else {
        PlanCanvas(
          page: loaded.page,
          preview: loaded.preview,
          markup: showsMarkup ? model.renderedMarkup : nil,
          camera: model.camera,
          focus: focus
        )
        overlay
      }
    }
    .ignoresSafeArea()
    .safeAreaInset(edge: .top) {
      if model.mode == .browse, model.contents.scale != nil { scaleChip }
    }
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
      distances: showsMeasurements && model.mode != .scale ? model.contents.distances : [],
      pins: showsPins && model.mode != .scale ? model.contents.markers : [],
      references: model.references,
      draft: model.overlayDraft,
      showsCrosshair: model.showsCrosshair,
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

  @ViewBuilder private func browseBar(_ page: PlanPage) -> some View {
    if model.contents.scale == nil {
      Button {
        model.start(.scale)
      } label: {
        Text("Set scale", bundle: .module)
      }
    }
    HStack(spacing: Space.xs) {
      ToolButton(symbol: "ruler", title: Text("Measure", bundle: .module)) {
        model.start(model.contents.scale == nil ? .scale : .measure)
      }
      ToolButton(symbol: "pencil.tip", title: Text("Mark up", bundle: .module)) {
        model.startMarkup(on: page)
      }
      ToolButton(symbol: "mappin.and.ellipse", title: Text("Pin a step", bundle: .module)) {
        model.start(.pin)
      }
    }
    .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    .padding(6)
    .frame(maxWidth: 520)
    .glassEffect(in: .capsule)
  }

  private var scaleChip: some View {
    Label {
      Text("Scale confirmed", bundle: .module)
    } icon: {
      Image(systemName: "checkmark")
    }
    .font(.subheadline.weight(.semibold))
    .foregroundStyle(.ink)
    .padding(.horizontal, Space.m)
    .padding(.vertical, Space.s)
    .background(.sunken, in: .capsule)
    .padding(.top, Space.xs)
  }

  @ToolbarContentBuilder private var toolbar: some ToolbarContent {
    switch model.mode {
    case .browse:
      ToolbarItem(placement: .topBarTrailing) {
        Menu {
          Section {
            Toggle(isOn: $showsMeasurements) { Text("Show measurements", bundle: .module) }
            Toggle(isOn: $showsPins) { Text("Show pins", bundle: .module) }
            Toggle(isOn: $showsMarkup) { Text("Show markup", bundle: .module) }
          }
          Button {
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
        .disabled(model.isFinishingMarkup)
      }
    }
  }

  private var focus: PagePoint? {
    focusedStepID.flatMap { id in model.contents.pins.first { $0.stepID == id }?.point }
  }

  private func load() async {
    guard loaded == nil, let plan = model.contents.plan, let file = model.contents.file else { return }
    do {
      isWaitingForFile = try await database.fileURL(for: file.id) == nil
      let page = try await PlanPage.load(from: database.waitForFile(file.id), pageIndex: plan.pageIndex)
      let preview = await page.preview(maxPixel: 1600)
      loaded = LoadedPage(page: page, preview: preview)
      loadError = nil
    } catch {
      guard !Task.isCancelled else { return }
      loadError = error as? PlanFileError ?? .unreadable
    }
  }
}

private struct ToolButton: View {
  let symbol: String
  let title: Text
  let action: () -> Void
  @ScaledMetric(relativeTo: .title2) private var iconHeight = 28.0

  var body: some View {
    Button(action: action) {
      VStack(spacing: Space.xs) {
        Image(systemName: symbol)
          .font(.title2)
          .frame(height: iconHeight)
        title
          .font(.footnote.weight(.semibold))
          .lineLimit(1)
          .minimumScaleFactor(0.7)
      }
      .foregroundStyle(.ink)
      .frame(maxWidth: .infinity, minHeight: TouchTarget.main)
      .contentShape(.capsule)
    }
    .buttonStyle(.plain)
    .accessibilityElement(children: .combine)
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
