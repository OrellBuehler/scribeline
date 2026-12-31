import Diagnostics
import Observation
import PaperKit
import PlanData
import ScribelineStore
import ScribelineUI
import SwiftUI

@MainActor @Observable final class PlanViewerModel {
  enum Mode: Equatable {
    case browse, scale, measure, pin, markup

    var usesCrosshair: Bool {
      switch self {
      case .browse, .markup: false
      case .scale, .measure, .pin: true
      }
    }
  }

  let camera = PlanCamera()
  private(set) var mode = Mode.browse
  private(set) var setup = ScaleSetup()
  private(set) var draft = LineDraft()
  private(set) var editedMarkup: PaperMarkup?
  private(set) var renderedMarkup: RenderedMarkup?
  private(set) var placedPoints = 0
  private(set) var isFinishingMarkup = false
  private(set) var hasDeletedPlan = false
  var problem: String?
  var distanceToRename: PlanDistance?

  @ObservationIgnored @Fetch var contents: PlanContents.Value
  @ObservationIgnored private let edits: PlanEdits
  @ObservationIgnored private var unsavedMarkup: PaperMarkup?
  @ObservationIgnored private var saveTask: Task<Void, Never>?
  @ObservationIgnored private var saveDelay: Task<Void, Never>?

  init(planID: Plan.ID) {
    @Dependency(\.defaultDatabase) var database
    edits = PlanEdits(planID: planID, database: database)
    _contents = Fetch(wrappedValue: PlanContents.Value(), PlanContents(planID: planID))
  }

  var references: [PlanLine] {
    guard mode == .scale, let scale = setup.scale else { return [] }
    return [scale.reference.line] + (scale.check.map { [$0.line] } ?? [])
  }

  var overlayDraft: LineDraft? {
    switch mode {
    case .scale: setup.canPlacePoint || setup.draft.line != nil ? setup.draft : nil
    case .measure: draft
    case .browse, .pin, .markup: nil
    }
  }

  var liveValue: DimensionValue? {
    draft.preview(to: camera.center)
      .flatMap(contents.estimate)
      .map { DimensionValue($0) }
  }

  func start(_ mode: Mode) {
    setup = ScaleSetup()
    draft = LineDraft()
    self.mode = mode
  }

  func finish() {
    start(.browse)
  }

  func placeScalePoint() {
    if setup.place(camera.center) {
      placedPoints += 1
    } else if let scale = setup.scale, let start = setup.draft.start,
      !scale.isSeparateDistance(PlanLine(start: start, end: camera.center))
    {
      problem = String(
        localized: "This is the first distance again. Pick a different one, so it can confirm the scale.",
        bundle: .module
      )
    }
  }

  func enterScaleLength(_ length: Length) {
    var entered = setup
    entered.enter(length)
    attempt {
      if entered.step == .confirmed, let scale = entered.scale { try edits.setScale(scale) }
      setup = entered
    }
  }

  func undoScalePoint() {
    setup.undo()
  }

  func repeatCheck() {
    setup.repeatCheck()
  }

  func startScaleOver() {
    setup.startOver()
  }

  func placeMeasurePoint() {
    if draft.place(camera.center) { placedPoints += 1 }
  }

  func undoMeasurePoint() {
    draft.undo()
  }

  func saveMeasurement(label: String) {
    guard let line = draft.line else { return }
    let label = label.trimmingCharacters(in: .whitespacesAndNewlines)
    attempt {
      try edits.addMeasurement(
        line,
        label: label.isEmpty ? String(localized: "Distance on the plan", bundle: .module) : label
      )
      draft = LineDraft()
    }
  }

  func renameMeasurement(_ id: MeasuredLength.ID, to label: String) {
    let label = label.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !label.isEmpty else { return }
    attempt { try edits.renameMeasurement(id, to: label) }
  }

  func deleteMeasurement(_ id: MeasuredLength.ID) {
    attempt { try edits.deleteMeasurement(id) }
  }

  func pin(_ stepID: Step.ID) {
    attempt {
      try edits.pin(stepID, at: camera.center)
      finish()
    }
  }

  func removePin(_ id: PlanPin.ID) {
    attempt { try edits.removePin(id) }
  }

  func rename(to title: String) {
    let title = title.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !title.isEmpty else { return }
    attempt { try edits.rename(to: title) }
  }

  func deletePlan() -> Bool {
    do {
      hasDeletedPlan = true
      try edits.deletePlan()
      return true
    } catch {
      hasDeletedPlan = false
      report(error)
      return false
    }
  }

  func startMarkup(on page: PlanPage) {
    do {
      editedMarkup =
        try edits.markup().map { try PaperMarkup(dataRepresentation: $0) }
        ?? PaperMarkup(bounds: page.bounds)
      start(.markup)
    } catch {
      Log.plans.error("markup can't be opened", error)
      problem = String(
        localized: "This markup cannot be opened here. It may come from a newer iOS version. It stays saved.",
        bundle: .module
      )
    }
  }

  func markupChanged(_ markup: PaperMarkup) {
    unsavedMarkup = markup
    saveDelay?.cancel()
    saveDelay = Task {
      try? await Task.sleep(for: .seconds(1))
      if !Task.isCancelled { saveMarkup() }
    }
  }

  func saveMarkup() {
    guard let markup = unsavedMarkup else { return }
    unsavedMarkup = nil
    saveTask = Task { [previous = saveTask] in
      await previous?.value
      do {
        try await edits.saveMarkup(markup.dataRepresentation())
      } catch {
        guard !contents.isMissing else { return }
        unsavedMarkup = unsavedMarkup ?? markup
        report(error)
      }
    }
  }

  func finishMarkup() async {
    guard !isFinishingMarkup else { return }
    isFinishingMarkup = true
    defer { isFinishingMarkup = false }
    await saveMarkupNow()
    guard unsavedMarkup == nil else { return }
    await renderMarkup()
    await saveMarkupNow()
    guard unsavedMarkup == nil else { return }
    finish()
    editedMarkup = nil
  }

  private func saveMarkupNow() async {
    saveDelay?.cancel()
    saveMarkup()
    await saveTask?.value
  }

  func planWentMissing() {
    saveDelay?.cancel()
    unsavedMarkup = nil
    editedMarkup = nil
    finish()
  }

  func renderMarkup() async {
    guard let data = try? edits.markup() else {
      renderedMarkup = nil
      return
    }
    let rendered = await RenderedMarkup.render(data)
    if !Task.isCancelled { renderedMarkup = rendered }
  }

  private func attempt(_ action: () throws -> Void) {
    do {
      try action()
    } catch {
      report(error)
    }
  }

  private func report(_ error: any Error) {
    Log.plans.error("change not saved", error)
    problem =
      if error is PlanEdits.Problem {
        String(localized: "The scale of this plan is not confirmed. Set it again before you measure.", bundle: .module)
      } else {
        error.localizedDescription
      }
  }
}
