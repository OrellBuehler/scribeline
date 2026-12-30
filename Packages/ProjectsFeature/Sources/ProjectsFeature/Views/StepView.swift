import ScribelineStore
import ScribelineUI
import SwiftUI

struct StepView: View {
  @State private var stepID: Step.ID
  @Fetch private var contents: ProjectContents.Value
  @Dependency(\.defaultDatabase) private var database
  @Environment(\.dismiss) private var dismiss
  @State private var isConfirming = false
  @State private var isEditing = false
  @State private var deleting: Step?
  @State private var readWarnings: Set<Step.ID> = []
  @State private var completions = 0

  init(step: Step) {
    _stepID = State(initialValue: step.id)
    _contents = Fetch(
      wrappedValue: ProjectContents.Value(),
      ProjectContents(projectID: step.projectID),
      animation: .default
    )
  }

  private var checklist: Checklist { contents.checklist }
  private var step: Step? { checklist.steps.first { $0.id == stepID } }

  var body: some View {
    ScrollView {
      if let step {
        VStack(alignment: .leading, spacing: Space.l) {
          heading(step)
          if let warning = step.warning, !step.isDone {
            Callout(.stop, title: localized("Stop and check first"), message: warning)
          }
          requirements(of: step)
          if !hasToReadWarning(of: step) {
            if !step.instructions.isEmpty {
              Text(step.instructions)
                .font(.title3)
                .foregroundStyle(.ink)
                .textSelection(.enabled)
            }
            measurements(of: step)
          }
          StepNotes(step: step)
          if let photos = contents.photos[step.id] { PhotoGrid(photos: photos) }
        }
        .padding(Space.l)
      }
    }
    .id(stepID)
    .scrollDismissesKeyboard(.interactively)
    .background(.canvas)
    .navigationTitle(title)
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      if let step {
        ToolbarItem(placement: .primaryAction) { menu(for: step) }
      }
    }
    .mainActionBar {
      if let step {
        AddPhotoButton(title: localized("Add a photo"), place: PhotoPlace(step))
          .buttonStyle(.sideAction)
        mainAction(for: step)
      }
    }
    .sensoryFeedback(.success, trigger: completions)
    .alert(localized("Have you checked this?"), isPresented: $isConfirming, presenting: step) { step in
      Button(localized("Yes, it is safe to go on")) { setCompleted(true, step) }
      Button(localized("Not yet"), role: .cancel) {}
    } message: { step in
      Text(step.warning ?? "")
    }
    .sheet(isPresented: $isEditing) {
      if let step { StepEditor(projectID: step.projectID, step: step, contents: contents) }
    }
    .deletesStep($deleting)
    .onChange(of: step == nil) { _, isGone in
      if isGone {
        isEditing = false
        dismiss()
      }
    }
  }

  private func hasToReadWarning(of step: Step) -> Bool {
    step.warning != nil && !step.isDone && checklist.missing(for: step.id).isEmpty && !readWarnings.contains(step.id)
  }

  private var title: String {
    checklist.number(of: stepID).map { localized("Step \($0) of \(checklist.steps.count)") } ?? ""
  }

  private func heading(_ step: Step) -> some View {
    VStack(alignment: .leading, spacing: Space.xs) {
      Text(step.title)
        .font(.largeTitle.bold())
        .foregroundStyle(.ink)
        .accessibilityAddTraits(.isHeader)
      if let room = contents.room(of: step) {
        Text(room.name)
          .font(.subheadline)
          .foregroundStyle(.inkSecondary)
      }
      if let date = step.completedAt {
        Label(localized("Done on \(date.formatted(date: .abbreviated, time: .omitted))"), systemImage: "checkmark.circle.fill")
          .font(.subheadline.weight(.semibold))
          .foregroundStyle(.ink)
          .padding(.top, Space.xs)
      }
    }
  }

  @ViewBuilder private func requirements(of step: Step) -> some View {
    let missing = checklist.missing(for: step.id)
    if !step.isDone, !missing.isEmpty {
      VStack(alignment: .leading, spacing: 0) {
        Text(localized("Do this first"))
          .font(.headline)
          .foregroundStyle(.ink)
          .padding(.bottom, Space.s)
        ForEach(missing) { earlier in
          Button { stepID = earlier.id } label: {
            HStack {
              Text(earlier.title)
                .multilineTextAlignment(.leading)
              Spacer(minLength: Space.s)
              Image(systemName: "chevron.right")
                .imageScale(.small)
                .foregroundStyle(.inkSecondary)
                .accessibilityHidden(true)
            }
            .frame(minHeight: TouchTarget.minimum)
            .contentShape(.rect)
          }
          .buttonStyle(.plain)
          .foregroundStyle(.ink)
          if earlier.id != missing.last?.id { Divider() }
        }
      }
      .card()
    }
  }

  @ViewBuilder private func measurements(of step: Step) -> some View {
    let items = contents.stepMeasurements[step.id] ?? []
    if let item = items.first, items.count == 1 {
      NavigationLink(value: item) {
        DimensionHero(item.label, value: value(of: item))
          .card()
      }
      .buttonStyle(.plain)
    } else if !items.isEmpty {
      VStack(spacing: 0) {
        ForEach(items) { item in
          NavigationLink(value: item) {
            MeasurementRow(item.label, value: value(of: item))
              .contentShape(.rect)
          }
          .buttonStyle(.plain)
          if item.id != items.last?.id { Divider() }
        }
      }
      .card()
    }
  }

  private func value(of item: StepMeasurement) -> DimensionValue? {
    contents.measurement(for: item).map { DimensionValue($0) }
  }

  @ViewBuilder private func mainAction(for step: Step) -> some View {
    if step.isDone {
      if let next = checklist.current {
        Button(localized("Next step")) { stepID = next.id }
      } else {
        Button(localized("Back to the project")) { dismiss() }
      }
    } else if let earlier = checklist.missing(for: step.id).first {
      Button(localized("Go to the step before")) { stepID = earlier.id }
    } else if hasToReadWarning(of: step) {
      Button(localized("I have read this")) { withAnimation { _ = readWarnings.insert(step.id) } }
    } else {
      Button(localized("Done")) { finish(step) }
    }
  }

  private func menu(for step: Step) -> some View {
    Menu(localized("More"), systemImage: "ellipsis") {
      if step.isDone {
        Button(localized("Mark as not done"), systemImage: "arrow.uturn.backward") { setCompleted(false, step) }
      } else if !checklist.missing(for: step.id).isEmpty {
        Button(localized("Mark as done anyway"), systemImage: "checkmark") { finish(step) }
      }
      Button(localized("Edit step"), systemImage: "pencil") { isEditing = true }
      Divider()
      Button(localized("Delete step"), systemImage: "trash", role: .destructive) { deleting = step }
    }
  }

  private func finish(_ step: Step) {
    if step.warning == nil || readWarnings.contains(step.id) {
      setCompleted(true, step)
    } else {
      isConfirming = true
    }
  }

  private func setCompleted(_ isCompleted: Bool, _ step: Step) {
    withErrorReporting {
      try database.write { try Step.setCompleted(isCompleted ? Date() : nil, id: step.id, in: $0) }
      if isCompleted { completions += 1 }
    }
  }
}

private struct StepNotes: View {
  let step: Step

  @Dependency(\.defaultDatabase) private var database
  @State private var text: String
  @State private var saved: String

  init(step: Step) {
    self.step = step
    _text = State(initialValue: step.notes)
    _saved = State(initialValue: step.notes)
  }

  var body: some View {
    VStack(alignment: .leading, spacing: Space.s) {
      Text(localized("Notes"))
        .font(.headline)
        .foregroundStyle(.ink)
      TextField(localized("Notes"), text: $text, prompt: Text(localized("Batch number, paint colour, what went wrong")), axis: .vertical)
        .lineLimit(3...)
        .foregroundStyle(.ink)
        .card()
    }
    .task(id: text) {
      guard (try? await Task.sleep(for: .milliseconds(500))) != nil else { return }
      save()
    }
    .onDisappear(perform: save)
    .onChange(of: step.notes) { _, notes in
      if text == saved { text = notes }
      saved = notes
    }
  }

  private func save() {
    guard text != saved else { return }
    withErrorReporting {
      try database.write { [text] in try Step.setNotes(text, id: step.id, in: $0) }
      saved = text
    }
  }
}

extension View {
  func deletesStep(_ step: Binding<Step?>) -> some View {
    modifier(DeleteStep(step: step))
  }
}

private struct DeleteStep: ViewModifier {
  @Binding var step: Step?
  @Dependency(\.defaultDatabase) private var database

  func body(content: Content) -> some View {
    content.alert(
      localized("Delete “\(step?.title ?? "")”?"),
      isPresented: Binding { step != nil } set: { if !$0 { step = nil } },
      presenting: step
    ) { step in
      Button(localized("Delete step"), role: .destructive) {
        withErrorReporting {
          try database.write { try Step.delete(id: step.id, in: $0) }
        }
      }
      Button(localized("Cancel"), role: .cancel) {}
    } message: { _ in
      Text(localized("Its notes and photos are deleted too. Measurements stay in the project."))
    }
  }
}
