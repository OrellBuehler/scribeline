#if os(iOS)
import ScribelineStore
import ScribelineUI
import SwiftUI
import Testing

@testable import FloorPlanner

@MainActor
struct ScreenRenderTests {
  struct Variant: Sendable {
    let name: String
    let isConfirmed: Bool
    let direction: LayingDirection
    let scheme: ColorScheme
    let size: DynamicTypeSize
  }

  nonisolated static let variants = [
    Variant(name: "confirmed", isConfirmed: true, direction: .lengthwise, scheme: .light, size: .large),
    Variant(name: "estimated", isConfirmed: false, direction: .diagonal, scheme: .light, size: .large),
    Variant(name: "dark", isConfirmed: true, direction: .crosswise, scheme: .dark, size: .large),
    Variant(name: "large-text", isConfirmed: true, direction: .lengthwise, scheme: .light, size: .accessibility2),
  ]

  @Test(arguments: variants)
  func render(variant: Variant) async throws {
    let room = SampleData.livingRoom
    let database = try appDatabase()
    try await database.write { db in
      try SampleData.insert(in: db)
      guard variant.isConfirmed else { return }
      for segment in room.shape!.segments {
        try MeasuredLength.insert {
          MeasuredLength(
            projectID: room.projectID, roomID: room.id, length: segment.length, source: .tape,
            placement: .wallLength(segment.id))
        }
        .execute(db)
      }
    }
    let model = withDependencies {
      $0.defaultDatabase = database
    } operation: {
      FloorPlannerModel(roomID: room.id)
    }
    model.draft.name = "Oak laminate"
    model.draft.boardLength = "1285"
    model.draft.boardWidth = "192"
    model.draft.boardsPerPack = "9"
    model.draft.direction = variant.direction
    await model.calculate()
    #expect(model.status == (variant.isConfirmed ? .confirmed : .estimated))
    let plan = try #require(model.plan)

    let cards = FloorPlannerContent(model: model, onEditRoom: {}).cards
    try save(cards.padding(16).background(.canvas), as: "planner-\(variant.name)", variant)
    let rows = VStack(spacing: 16) {
      ForEach(CutList(plan).rows.prefix(4)) { CutListRow(row: $0).card() }
    }
    try save(rows.padding(16).background(.canvas), as: "cuts-\(variant.name)", variant)
  }

  private func save(_ view: some View, as name: String, _ variant: Variant) throws {
    let renderer = ImageRenderer(
      content:
        view
        .frame(width: 390)
        .environment(\.colorScheme, variant.scheme)
        .dynamicTypeSize(variant.size)
    )
    renderer.scale = 2
    let image = try #require(renderer.uiImage?.pngData())
    guard let folder = ProcessInfo.processInfo.environment["GALLERY_DIR"] else { return }
    try image.write(to: URL(filePath: folder).appending(path: "\(name).png"))
  }
}
#endif
