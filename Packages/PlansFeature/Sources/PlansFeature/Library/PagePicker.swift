import PDFKit
import ScribelineUI
import SwiftUI

struct PagePicker: View {
  let file: PlanFile
  let onChoose: ([Int]) -> Void
  @State private var chosen: Set<Int> = []
  @State private var document: PDFDocument?
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      ScrollView {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 140), spacing: Space.l)], spacing: Space.l) {
          ForEach(0..<file.pageCount, id: \.self) { page in
            Button {
              chosen.formSymmetricDifference([page])
            } label: {
              PageCell(document: document, page: page, isChosen: chosen.contains(page))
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
          Text("Add \(chosen.count) plans", bundle: .module)
        }
        .disabled(chosen.isEmpty)
      }
    }
    .onAppear { document = PDFDocument(url: file.url) }
    .interactiveDismissDisabled(!chosen.isEmpty)
  }
}

private struct PageCell: View {
  let document: PDFDocument?
  let page: Int
  let isChosen: Bool
  @State private var thumbnail: UIImage?

  var body: some View {
    VStack(spacing: Space.s) {
      Rectangle()
        .fill(.white)
        .aspectRatio(1, contentMode: .fit)
        .overlay {
          if let thumbnail {
            Image(uiImage: thumbnail)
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
        }
      Text("Page \(page + 1)", bundle: .module)
        .font(.subheadline)
        .foregroundStyle(.ink)
    }
    .contentShape(.rect)
    .accessibilityElement(children: .combine)
    .accessibilityAddTraits(isChosen ? [.isButton, .isSelected] : .isButton)
    .task(id: document) {
      thumbnail = document?.page(at: page)?.thumbnail(of: CGSize(width: 480, height: 480), for: .cropBox)
    }
  }
}
