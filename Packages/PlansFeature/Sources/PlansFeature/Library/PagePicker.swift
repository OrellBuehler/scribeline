import ScribelineUI
import SwiftUI

struct PagePicker: View {
  let file: PlanFile
  let onChoose: ([Int]) -> Void
  @State private var chosen: Set<Int> = []
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      ScrollView {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: Space.l)], spacing: Space.l) {
          ForEach(0..<file.pageCount, id: \.self) { page in
            Button {
              chosen.formSymmetricDifference([page])
            } label: {
              PageCell(url: file.url, page: page, isChosen: chosen.contains(page))
            }
            .buttonStyle(.plain)
          }
        }
        .padding(Space.l)
      }
      .background(.canvas)
      .navigationTitle(Text("Choose pages", bundle: .module))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          Button(role: .close) { dismiss() }
        }
      }
      .mainActionBar {
        Button {
          onChoose(chosen.sorted())
        } label: {
          chosen.isEmpty ? Text("Add plan", bundle: .module) : Text("Add \(chosen.count) plans", bundle: .module)
        }
        .disabled(chosen.isEmpty)
      }
    }
    .interactiveDismissDisabled(!chosen.isEmpty)
  }
}

private struct PageCell: View {
  let url: URL
  let page: Int
  let isChosen: Bool
  @State private var thumbnail: CGImage?

  var body: some View {
    VStack(spacing: Space.s) {
      Rectangle()
        .fill(.white)
        .aspectRatio(1, contentMode: .fit)
        .overlay {
          if let thumbnail {
            Image(decorative: thumbnail, scale: 1)
              .resizable()
              .scaledToFit()
          }
        }
        .clipShape(.rect(cornerRadius: Radius.control, style: .continuous))
        .overlay {
          RoundedRectangle(cornerRadius: Radius.control, style: .continuous)
            .strokeBorder(isChosen ? .action : .hairline, lineWidth: isChosen ? 3 : 1)
        }
        .overlay(alignment: .topTrailing) {
          Image(systemName: isChosen ? "checkmark.circle.fill" : "circle")
            .font(.title2)
            .foregroundStyle(isChosen ? .action : .mark)
            .padding(Space.s)
            .accessibilityHidden(true)
        }
      Text("Page \(page + 1)", bundle: .module)
        .font(.subheadline)
        .foregroundStyle(.ink)
    }
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(isChosen ? .isSelected : [])
    .task {
      thumbnail = try? await PlanPage.load(from: url, pageIndex: page).preview(maxPixel: 480)
    }
  }
}
