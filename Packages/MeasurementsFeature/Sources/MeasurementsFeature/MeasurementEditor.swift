import MeasurementInput
import ScribelineCore
import ScribelineUI
import SwiftUI

struct MeasurementEditor: View {
  let title: String
  let rooms: [Room]
  let plans: [Plan]
  let photos: [Photo]
  let laser: LaserConnection
  let save: (MeasuredLength) -> Void

  @State private var draft: MeasurementDraft
  @State private var hasChanges = false
  @State private var asksToDiscard = false
  @AppStorage("lengthUnit") private var unit = LengthUnit.millimeters
  @Environment(\.dismiss) private var dismiss

  init(
    title: String,
    draft: MeasurementDraft,
    rooms: [Room],
    plans: [Plan],
    photos: [Photo],
    laser: LaserConnection = .shared,
    save: @escaping (MeasuredLength) -> Void
  ) {
    self.title = title
    self.rooms = rooms
    self.plans = plans
    self.photos = photos
    self.laser = laser
    self.save = save
    _draft = State(initialValue: draft)
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: Space.l) {
          LengthCard(draft: $draft, laser: laser)
          details.card()
          attachments
        }
        .padding(Space.l)
      }
      .scrollDismissesKeyboard(.interactively)
      .background(.canvas)
      .navigationTitle(title)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button {
            if hasChanges { asksToDiscard = true } else { dismiss() }
          } label: {
            Text("Cancel", bundle: .module)
          }
          .confirmationDialog(
            Text("Discard this measurement?", bundle: .module),
            isPresented: $asksToDiscard,
            titleVisibility: .visible
          ) {
            Button(role: .destructive) { dismiss() } label: { Text("Discard", bundle: .module) }
          }
        }
      }
      .mainActionBar {
        Button(action: finish) { Text("Save", bundle: .module) }
          .disabled(draft.measurement(at: .now) == nil)
      }
    }
    .interactiveDismissDisabled(hasChanges)
    .onChange(of: draft) { hasChanges = true }
    .onChange(of: draft.entry.unit) { unit = draft.entry.unit }
  }

  private var details: some View {
    VStack(alignment: .leading, spacing: Space.l) {
      TextField(text: $draft.label) { Text("What is it? For example: niche, width at the bottom", bundle: .module) }
        .font(.headline)
      Divider()
      LabeledContent {
        Picker(selection: $draft.source) {
          ForEach(draft.sources, id: \.self) { source in
            Text(source.name).tag(source)
          }
        } label: {
          Text("Measured with", bundle: .module)
        }
      } label: {
        Text("Measured with", bundle: .module)
        Text(statusText)
      }
      Divider()
      TextField(text: $draft.note, axis: .vertical) { Text("Note", bundle: .module) }
    }
    .foregroundStyle(.ink)
  }

  private var statusText: String {
    draft.source.status == .confirmed
      ? String(localized: "Confirmed, can be used for cutting", bundle: .module)
      : String(localized: "Estimated, measure again before you cut", bundle: .module)
  }

  @ViewBuilder private var attachments: some View {
    if !(rooms.isEmpty && plans.isEmpty && photos.isEmpty) {
      VStack(alignment: .leading, spacing: Space.m) {
        if !rooms.isEmpty {
          AttachmentPicker(selection: $draft.roomID, options: rooms.map { ($0.id, $0.name) }) {
            Text("Room", bundle: .module)
          }
        }
        if !plans.isEmpty {
          AttachmentPicker(selection: $draft.planID, options: plans.map { ($0.id, $0.title) }) {
            Text("Plan", bundle: .module)
          }
        }
        if !photos.isEmpty {
          AttachmentPicker(selection: $draft.photoID, options: photos.map { ($0.id, $0.title) }) {
            Text("Photo", bundle: .module)
          }
        }
      }
      .card()
    }
  }

  private func finish() {
    guard let measurement = draft.measurement(at: .now) else { return }
    save(measurement)
    dismiss()
  }
}

private struct AttachmentPicker<Label: View>: View {
  @Binding var selection: UUID?
  let options: [(id: UUID, name: String)]
  @ViewBuilder let label: Label

  var body: some View {
    LabeledContent {
      Picker(selection: $selection) {
        Text("None", bundle: .module).tag(UUID?.none)
        ForEach(options, id: \.id) { option in
          Text(option.name).tag(UUID?.some(option.id))
        }
      } label: {
        label
      }
    } label: {
      label
    }
    .foregroundStyle(.ink)
  }
}
