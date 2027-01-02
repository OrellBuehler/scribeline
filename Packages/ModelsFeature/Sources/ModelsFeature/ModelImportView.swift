import Diagnostics
import ScribelineStore
import ScribelineUI
import SwiftUI

struct ModelImportView: View {
  @Bindable var draft: ModelImportDraft
  let save: (ImportedModel) async throws -> Void

  @Environment(\.dismiss) private var dismiss
  @State private var isSaving = false
  @State private var error: (any Error)?

  var body: some View {
    NavigationStack {
      ScrollView {
        VStack(spacing: Space.l) {
          ModelPreview(entity: draft.preview, size: draft.size, upAxis: draft.upAxis)
            .frame(height: 300)
            .card(padding: 0)

          VStack(alignment: .leading, spacing: Space.l) {
            if let size = draft.size {
              ModelSizeText(size: size)
            }
            if draft.needsConversion {
              Picker(selection: $draft.unit) {
                ForEach(ModelUnit.choices, id: \.self) { Text(verbatim: $0.symbol) }
              } label: {
                Text("Unit in the file", bundle: .module)
              }
              .pickerStyle(.segmented)
              Text("OBJ and STL files don’t say which unit they use. Pick the one that gives the real size.", bundle: .module)
                .font(.footnote)
                .foregroundStyle(.inkSecondary)
              Divider()
              Toggle(isOn: Binding { draft.upAxis == .z } set: { draft.upAxis = $0 ? .z : .y }) {
                Text("Turn upright", bundle: .module)
              }
              .tint(.green)
            }
          }
          .card()

          if draft.hasMissingFiles {
            Callout(
              .note,
              title: String(localized: "Some colours are missing", bundle: .module),
              message: String(localized: "To keep them, put the .mtl file and its images in the same folder as the OBJ file and select them together.", bundle: .module)
            )
          }

          TextField(text: $draft.name) { Text("Name", bundle: .module) }
            .font(.body)
            .submitLabel(.done)
            .card()
        }
        .padding(Space.l)
      }
      .background(.canvas)
      .navigationTitle(Text("Is this the right size?", bundle: .module))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(role: .cancel) { dismiss() }
        }
      }
      .mainActionBar {
        Button(action: finish) {
          if isSaving {
            ProgressView().tint(.onAction)
          } else {
            Text("Save", bundle: .module)
          }
        }
      }
      .disabled(isSaving)
    }
    .interactiveDismissDisabled(isSaving)
    .errorAlert($error)
  }

  private func finish() {
    isSaving = true
    Task {
      do {
        try await save(draft.finish())
        Log.models.info("model saved")
        dismiss()
      } catch {
        Log.models.error("model not saved", error)
        self.error = error
      }
      isSaving = false
    }
  }
}

struct ModelSizeText: View {
  let size: ModelSize

  var body: some View {
    VStack(alignment: .leading, spacing: Space.xs) {
      Text(verbatim: size.formatted)
        .font(.title.weight(.semibold).monospacedDigit())
        .foregroundStyle(.ink)
        .contentTransition(.numericText())
        .accessibilityLabel(Text("Width \(size.width.formatted()), depth \(size.depth.formatted()), height \(size.height.formatted())", bundle: .module))
      Text("Width × depth × height", bundle: .module)
        .font(.subheadline)
        .foregroundStyle(.inkSecondary)
        .accessibilityHidden(true)
    }
    .frame(maxWidth: .infinity, alignment: .leading)
  }
}

extension View {
  func errorAlert(_ error: Binding<(any Error)?>) -> some View {
    alert(
      Text("That didn’t work", bundle: .module),
      isPresented: Binding { error.wrappedValue != nil } set: { if !$0 { error.wrappedValue = nil } }
    ) {
      Button { } label: { Text("OK", bundle: .module) }
    } message: {
      Text(verbatim: error.wrappedValue?.localizedDescription ?? "")
    }
  }
}
