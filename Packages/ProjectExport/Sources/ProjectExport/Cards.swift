import ExportData
import ScribelineUI
import SwiftUI

struct ProgressCard: View {
  let title: String
  let label: Text
  let value: Double

  var body: some View {
    VStack(alignment: .leading, spacing: Space.m) {
      Text(verbatim: title)
        .font(.title2.bold())
        .foregroundStyle(.ink)
      ProgressView(value: value) {
        label.foregroundStyle(.inkSecondary)
      }
    }
    .card()
  }
}

struct ContentsCard: View {
  let title: String
  let byteCount: Int
  let manifest: ProjectManifest

  var body: some View {
    VStack(alignment: .leading, spacing: Space.l) {
      VStack(alignment: .leading, spacing: Space.xs) {
        Text(verbatim: title)
          .font(.title2.bold())
          .foregroundStyle(.ink)
        Text(Int64(byteCount), format: .byteCount(style: .file))
          .foregroundStyle(.inkSecondary)
      }
      row(Text("Photos", bundle: .module), count: manifest.photos.count)
      row(Text("Room scans", bundle: .module), count: manifest.rooms.count { $0.scanFileID != nil })
      row(Text("Plans", bundle: .module), count: manifest.plans.count)
      row(Text("3D models", bundle: .module), count: manifest.models.count)
      row(Text("Measurements", bundle: .module), count: manifest.measurements.count)
      row(Text("Steps", bundle: .module), count: manifest.steps.count)
      row(Text("Shopping list", bundle: .module), count: manifest.purchases.count)
    }
    .card()
  }

  @ViewBuilder private func row(_ label: Text, count: Int) -> some View {
    if count > 0 {
      LabeledContent {
        Text(count, format: .number).monospacedDigit()
      } label: {
        label
      }
      .foregroundStyle(.ink)
    }
  }
}
