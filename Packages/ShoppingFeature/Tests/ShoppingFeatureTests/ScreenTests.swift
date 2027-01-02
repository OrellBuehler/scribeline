#if os(iOS)
import ScribelineStore
import SwiftUI
import Testing
import UIKit

@testable import ShoppingFeature

@MainActor
@Suite(.serialized)
struct ScreenTests {
  nonisolated static let planks = Purchase(
    projectID: SampleData.floor.id, name: "Oak laminate 8 mm", quantity: 11, unit: "packs", priceInCents: 4495, shop: "Example DIY",
    purchasedQuantity: 4, link: URL(string: "https://shop.example/oak"), barcode: "4006381333931", brand: "Floorco",
    articleNumber: "10476015", details: "1285 × 192 × 8 mm\n9 planks per pack\nWith click joint", currency: "CHF")
  nonisolated static let purchases = [
    planks,
    Purchase(projectID: SampleData.floor.id, name: "Underlay 2.2 mm", quantity: 2, unit: "packs", shop: "Example DIY"),
    Purchase(projectID: SampleData.floor.id, name: "Skirting board, oak, 240 cm", quantity: 8, shop: "Wood shop"),
    Purchase(projectID: SampleData.floor.id, name: "Wood glue", quantity: 0.5, unit: "kg"),
    Purchase(projectID: SampleData.floor.id, name: "Spacer wedges", quantity: 1, unit: "packs", purchasedAt: Date()),
  ]

  @Test(arguments: [ColorScheme.light, .dark]) func list(scheme: ColorScheme) async throws {
    try await render("list-\(scheme)", scheme: scheme) { ShoppingListView(projectID: SampleData.floor.id) }
  }

  @Test func listWithLargeText() async throws {
    try await render("list-large", size: .accessibilityLarge) { ShoppingListView(projectID: SampleData.floor.id) }
  }

  @Test func emptyList() async throws {
    try await render("list-empty") { ShoppingListView(projectID: SampleData.wardrobe.id) }
  }

  @Test func product() async throws {
    try await render("product") { PurchaseView(purchaseID: Self.planks.id) }
  }

  @Test func editor() async throws {
    try await render("editor") {
      PurchaseEditor(.existing(Self.planks), draft: PurchaseDraft(Self.planks)) { _ in }
    }
  }

  @Test func shopPage() async throws {
    try await render("shop-page") { ShopPageView(projectID: SampleData.floor.id) }
  }

  @Test(arguments: ["", "4006381333931", "4009071035504"]) func scan(code: String) async throws {
    try await render("scan-\(code)") {
      let model = ScanModel(projectID: SampleData.floor.id)
      return ScanView(model: model)
        .task {
          try? await model.$purchases.load()
          model.scan(code)
        }
    }
  }

  @Test(arguments: ["", "4006381333931"]) func scanChecksOff(code: String) async throws {
    try await render("scan-checks-off-\(code)") {
      let model = ScanModel(projectID: SampleData.floor.id, checksOff: true)
      return ScanView(model: model)
        .task {
          try? await model.$purchases.load()
          model.scan(code)
        }
    }
  }

  @Test(arguments: [ColorScheme.light, .dark]) func settings(scheme: ColorScheme) async throws {
    try await render("settings-\(scheme)", scheme: scheme) {
      Form { ShoppingSettings() }
        .scrollContentBackground(.hidden)
        .background(.canvas)
    }
  }

  @Test func picturesAreMadeSmaller() throws {
    let image = UIGraphicsImageRenderer(size: CGSize(width: 1200, height: 600)).image { _ in }
    let picture = try #require(image.pngData())
    let small = try #require(smallPicture(picture))
    #expect(UIImage(data: small)?.size == CGSize(width: 800, height: 400))
    #expect(smallPicture(Data("no picture".utf8)) == nil)
  }

  private func render(
    _ name: String, scheme: ColorScheme = .light, size: UIContentSizeCategory = .large, @ViewBuilder content: () -> some View
  ) async throws {
    try await withDependencies {
      try $0.bootstrapSampleDatabase()
    } operation: {
      @Dependency(\.defaultDatabase) var database
      try await database.write { db in try Purchase.insert { Self.purchases }.execute(db) }
      let root = content()
      let window = UIWindow(frame: CGRect(x: 0, y: 0, width: 402, height: 874))
      window.overrideUserInterfaceStyle = scheme == .dark ? .dark : .light
      window.traitOverrides.preferredContentSizeCategory = size
      window.rootViewController = UIHostingController(rootView: NavigationStack { root }.tint(.ink))
      window.isHidden = false
      window.layoutIfNeeded()
      try await Task.sleep(for: .seconds(1))
      window.layoutIfNeeded()
      var image = picture(of: window)
      for type in [UINavigationBar.self, UIControl.self] as [UIView.Type] where !isDrawn(image) {
        hide(type, in: window)
        image = picture(of: window)
      }
      #expect(isDrawn(image))
      guard let folder = ProcessInfo.processInfo.environment["GALLERY_DIR"] else { return }
      try image.pngData()?.write(to: URL(filePath: folder).appending(path: "\(name).png"))
    }
  }

  private func picture(of window: UIWindow) -> UIImage {
    UIGraphicsImageRenderer(bounds: window.bounds).image { window.layer.render(in: $0.cgContext) }
  }

  private func hide(_ type: UIView.Type, in view: UIView) {
    for subview in view.subviews {
      if subview.isKind(of: type) { subview.isHidden = true } else { hide(type, in: subview) }
    }
  }

  private func isDrawn(_ image: UIImage) -> Bool {
    let size = CGSize(width: 40, height: 80)
    let small = UIGraphicsImageRenderer(size: size).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
    guard let bytes = small.cgImage?.dataProvider?.data as Data? else { return false }
    return Set(bytes).count > 16
  }
}
#endif
