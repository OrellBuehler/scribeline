#if os(iOS)
import ScribelineStore
import SwiftUI

public struct FloorPlannerView: View {
  @State private var model: FloorPlannerModel
  private let onEditRoom: () -> Void

  public init(roomID: Room.ID, onEditRoom: @escaping () -> Void) {
    self.onEditRoom = onEditRoom
    _model = State(wrappedValue: FloorPlannerModel(roomID: roomID))
  }

  public var body: some View {
    FloorPlannerContent(model: model, onEditRoom: onEditRoom)
      .navigationTitle(Text("Floor planner", bundle: .module))
      .navigationBarTitleDisplayMode(.inline)
      .task(id: model.input) { await model.calculate() }
      .onChange(of: model.draft) { model.save() }
      .onChange(of: model.stored) { model.reload() }
  }
}

#Preview(traits: .dependencies { try $0.bootstrapSampleDatabase() }) {
  NavigationStack {
    FloorPlannerView(roomID: SampleData.livingRoom.id) {}
  }
}
#endif
