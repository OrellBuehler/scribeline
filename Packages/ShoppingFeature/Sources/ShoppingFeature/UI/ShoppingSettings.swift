#if os(iOS)
import ScribelineUI
import SwiftUI

public struct ShoppingSettings: View {
  @AppStorage(ScanModel.checksOffKey) private var checksOff = false

  public init() {}

  public var body: some View {
    Section {
      Toggle(isOn: $checksOff) { Text("Check off when scanned", bundle: .module) }
        .tint(.green)
    } header: {
      Text("Shopping list", bundle: .module)
    } footer: {
      Text(
        "A scan in the shop checks off the full amount right away. When this is off, you see the amount first and check it off with one tap.",
        bundle: .module)
    }
    .listRowBackground(Color.surface)
  }
}
#endif
