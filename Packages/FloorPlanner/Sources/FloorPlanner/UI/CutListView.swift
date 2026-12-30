#if os(iOS)
import ScribelineCore
import ScribelineUI
import SwiftUI

struct CutListView: View {
  let plan: FloorPlan

  var body: some View {
    List {
      Section {
        LayoutDrawing(plan: plan, isConfirmed: true)
          .padding(.vertical, Space.s)
      } footer: {
        Text("Every row starts on the side of the numbers.", bundle: .module)
      }
      .listRowBackground(Color.surface)

      Section {
        ForEach(CutList(plan).rows) { row in
          CutListRow(row: row)
        }
      } footer: {
        Text(
          "Each length is the longest side of the piece. Hold it against the wall before you cut. Cut to length first and rip after that, because offcuts go into other rows.",
          bundle: .module
        )
      }
      .listRowBackground(Color.surface)
    }
    .scrollContentBackground(.hidden)
    .background(.canvas)
    .navigationTitle(Text("Cut list", bundle: .module))
    .navigationBarTitleDisplayMode(.inline)
  }
}

struct CutListRow: View {
  let row: CutList.Row

  var body: some View {
    VStack(alignment: .leading, spacing: Space.s) {
      HStack(alignment: .firstTextBaseline) {
        Text("Row \(row.number)", bundle: .module)
          .font(.headline)
        Spacer()
        if let width = row.ripWidth {
          Text("Rip to \(width.formatted())", bundle: .module)
            .font(.subheadline.weight(.semibold).monospacedDigit())
        }
      }
      if row.isShaped {
        Text("Trim to the shape of the wall", bundle: .module)
          .font(.subheadline)
          .foregroundStyle(.inkSecondary)
      }
      ForEach(Array(row.runs.enumerated()), id: \.offset) { index, run in
        if index > 0 { Divider() }
        if let cut = run.first {
          if run.fullBoards == 0, run.last == nil {
            line(Text("One piece", bundle: .module), cut)
          } else {
            line(Text("Start with", bundle: .module), cut)
          }
        }
        if run.fullBoards > 0 {
          LabeledContent {
            Text(verbatim: "\(run.fullBoards)")
              .font(.title3.weight(.semibold).monospacedDigit())
              .foregroundStyle(.ink)
          } label: {
            Text("Full planks", bundle: .module)
          }
        }
        if let cut = run.last {
          line(Text("End with", bundle: .module), cut)
        }
      }
    }
    .foregroundStyle(.ink)
    .padding(.vertical, Space.xs)
    .accessibilityElement(children: .combine)
  }

  private func line(_ label: Text, _ cut: CutList.Cut) -> some View {
    LabeledContent {
      Text(verbatim: cut.length.formatted())
        .font(.title3.weight(.semibold).monospacedDigit())
        .foregroundStyle(.ink)
    } label: {
      label
      if let origin = cut.offcutFromRow {
        Group {
          if origin == row.number {
            Text("Offcut from this row", bundle: .module)
          } else {
            Text("Offcut from row \(origin)", bundle: .module)
          }
        }
        .foregroundStyle(.inkSecondary)
      }
    }
  }
}
#endif
