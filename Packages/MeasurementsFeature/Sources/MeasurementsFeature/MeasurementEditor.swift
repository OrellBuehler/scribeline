import MeasurementInput
import PhotosUI
import ScribelineStore
import ScribelineUI
import SwiftUI

struct MeasurementEditor: View {
  let stepMeasurementID: StepMeasurement.ID?
  let laser: LaserConnection
  private var project: ProjectMeasurements

  @State private var draft: MeasurementDraft
  @State private var newPhoto: NewPhoto?
  @State private var preview: UIImage?
  @State private var pickedPhoto: PhotosPickerItem?
  @State private var isLoadingPhoto = false
  @State private var hasChanges = false
  @State private var asksToDiscard = false
  @State private var failure: Failure?
  @AppStorage("lengthUnit") private var unit = LengthUnit.millimeters
  @Dependency(\.defaultDatabase) private var database
  @Environment(\.dismiss) private var dismiss
  @FocusState private var focus: EntryField?

  init(draft: MeasurementDraft, stepMeasurementID: StepMeasurement.ID? = nil, laser: LaserConnection = .shared) {
    self.stepMeasurementID = stepMeasurementID
    self.laser = laser
    project = ProjectMeasurements(draft.projectID)
    _draft = State(initialValue: draft)
  }

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(alignment: .leading, spacing: Space.l) {
          LengthCard(draft: $draft, laser: laser, focus: $focus)
          details.card()
          if showsRooms || showsPlans || draft.canChoosePhoto {
            attachments.card()
          }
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
            Text("Discard your changes?", bundle: .module),
            isPresented: $asksToDiscard,
            titleVisibility: .visible
          ) {
            Button(role: .destructive) { dismiss() } label: { Text("Discard", bundle: .module) }
          }
        }
        ToolbarItemGroup(placement: .keyboard) {
          Spacer()
          Button { focus = nil } label: { Text("Done", bundle: .module) }
        }
      }
      .mainActionBar {
        let measurement = draft.measurement(at: .now)
        Button(action: save) {
          if draft.replaced != nil, let measurement {
            Text("Use \(measurement.formatted(draft.entry.unit))", bundle: .module)
          } else {
            Text("Save", bundle: .module)
          }
        }
        .disabled(measurement == nil || isLoadingPhoto)
      }
      .alert($failure)
    }
    .interactiveDismissDisabled(hasChanges)
    .onChange(of: draft) { hasChanges = true }
    .onChange(of: draft.entry.unit) { unit = draft.entry.unit }
    .onChange(of: pickedPhoto) { loadPhoto() }
  }

  private var title: String {
    if draft.replaced != nil {
      String(localized: "Measure again", bundle: .module)
    } else if draft.isNew {
      String(localized: "New measurement", bundle: .module)
    } else {
      String(localized: "Edit measurement", bundle: .module)
    }
  }

  private var details: some View {
    VStack(alignment: .leading, spacing: Space.l) {
      LabeledContent {
        Picker(selection: $draft.source) {
          ForEach(draft.sources, id: \.self) { source in
            Text(source.name).tag(source)
          }
        } label: {
          Text("Source", bundle: .module)
        }
      } label: {
        Text("Source", bundle: .module)
      }
      if draft.measurement(at: .now) != nil {
        Text(statusText)
          .font(.footnote)
          .foregroundStyle(.inkSecondary)
      }
      Divider()
      TextField(text: $draft.note, axis: .vertical) { Text("Note", bundle: .module) }
        .focused($focus, equals: .note)
    }
    .foregroundStyle(.ink)
  }

  private var statusText: String {
    draft.source.status == .confirmed
      ? String(localized: "Confirmed. You can cut to this length.", bundle: .module)
      : String(localized: "Estimated. Measure again before you cut.", bundle: .module)
  }

  private var showsRooms: Bool { draft.canChooseRoom && !project.rooms.isEmpty }
  private var showsPlans: Bool { draft.canChoosePlan && !project.plans.isEmpty }

  private var attachments: some View {
    VStack(alignment: .leading, spacing: Space.m) {
      if showsRooms {
        AttachmentPicker(
          title: String(localized: "Room", bundle: .module),
          selection: $draft.roomID,
          options: project.rooms.map { ($0.id, $0.name) }
        )
      }
      if showsPlans {
        AttachmentPicker(
          title: String(localized: "Plan", bundle: .module),
          selection: $draft.planID,
          options: project.plans.map { ($0.id, $0.title) }
        )
      }
      if draft.canChoosePhoto {
        photoChoice
      }
    }
  }

  @ViewBuilder private var photoChoice: some View {
    if !project.photos.isEmpty, newPhoto == nil {
      AttachmentPicker(
        title: String(localized: "Photo", bundle: .module),
        selection: $draft.photoID,
        options: project.photos.map { ($0.id, $0.title) }
      )
    }
    if let preview {
      Image(uiImage: preview)
        .resizable()
        .scaledToFit()
        .frame(maxWidth: .infinity, maxHeight: 240)
        .clipShape(.rect(cornerRadius: Radius.control, style: .continuous))
        .accessibilityLabel(Text("Photo", bundle: .module))
      Button {
        pickedPhoto = nil
        newPhoto = nil
        self.preview = nil
      } label: {
        Text("Remove photo", bundle: .module)
      }
      .buttonStyle(.sideAction)
    } else if isLoadingPhoto {
      ProgressView().frame(maxWidth: .infinity, minHeight: TouchTarget.minimum)
    } else {
      PhotosPicker(selection: $pickedPhoto, matching: .images) {
        Label { Text("Add a photo", bundle: .module) } icon: { Image(systemName: "photo") }
      }
      .buttonStyle(.sideAction)
    }
  }

  private func loadPhoto() {
    guard let pickedPhoto else { return }
    isLoadingPhoto = true
    Task {
      defer { isLoadingPhoto = false }
      do {
        let data = try await pickedPhoto.loadTransferable(type: Data.self)
        let image = await data.flatMap(UIImage.init(data:))?
          .byPreparingThumbnail(ofSize: CGSize(width: 1200, height: 1200))
        guard let data, let image else {
          self.pickedPhoto = nil
          failure = Failure(message: String(localized: "The photo could not be read.", bundle: .module))
          return
        }
        let type = pickedPhoto.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
        newPhoto = NewPhoto(data: data, name: "photo.\(type)")
        preview = image
        hasChanges = true
      } catch {
        self.pickedPhoto = nil
        failure = Failure(error)
      }
    }
  }

  private func save() {
    failure = Failure {
      try database.write { try draft.save(at: .now, with: newPhoto, for: stepMeasurementID, in: $0) }
    }
    if failure == nil { dismiss() }
  }
}

private struct AttachmentPicker: View {
  let title: String
  @Binding var selection: UUID?
  let options: [(id: UUID, name: String)]

  var body: some View {
    LabeledContent(title) {
      Picker(title, selection: $selection) {
        Text("None", bundle: .module).tag(UUID?.none)
        ForEach(options, id: \.id) { option in
          Text(option.name).tag(UUID?.some(option.id))
        }
      }
    }
    .foregroundStyle(.ink)
  }
}
