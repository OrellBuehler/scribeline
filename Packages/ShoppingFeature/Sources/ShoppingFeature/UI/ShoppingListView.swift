#if os(iOS)
import ScribelineStore
import ScribelineUI
import SwiftUI

public struct ShoppingListView: View {
  private enum Adding: Identifiable {
    case fromPage, typed

    var id: Self { self }
  }

  private let projectID: Project.ID
  @FetchAll private var purchases: [Purchase]
  @Dependency(\.defaultDatabase) private var database
  @State private var adding: Adding?

  public init(projectID: Project.ID) {
    self.projectID = projectID
    _purchases = FetchAll(Purchase.where { $0.projectID.eq(projectID) }, animation: .default)
  }

  public var body: some View {
    let list = ShoppingList(purchases)
    List {
      if list.count > 0 {
        progress(of: list)
        ForEach(list.shops) { shop in
          Section {
            ForEach(shop.purchases, content: row)
          } header: {
            if shop.name.isEmpty {
              Text("No shop yet", bundle: .module)
            } else {
              Text(verbatim: shop.name)
            }
          }
          .listRowBackground(Color.surface)
        }
        if !list.bought.isEmpty {
          Section {
            ForEach(list.bought, content: row)
          } header: {
            Text("Bought", bundle: .module)
          }
          .listRowBackground(Color.surface)
        }
      }
    }
    .listSectionSpacing(Space.l)
    .scrollContentBackground(.hidden)
    .background(.canvas)
    .overlay {
      if list.count == 0 { empty }
    }
    .navigationTitle(Text("Shopping list", bundle: .module))
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Menu {
          Button {
            adding = .fromPage
          } label: {
            Label { Text("From a shop page", bundle: .module) } icon: { Image(systemName: "link") }
          }
          Button {
            adding = .typed
          } label: {
            Label { Text("Type it in", bundle: .module) } icon: { Image(systemName: "keyboard") }
          }
        } label: {
          Label { Text("Add a product", bundle: .module) } icon: { Image(systemName: "plus") }
        }
      }
    }
    .mainActionBar {
      if list.count == 0 {
        Button {
          adding = .fromPage
        } label: {
          Text("Add from a shop page", bundle: .module)
        }
      } else {
        NavigationLink {
          ScanView(projectID: projectID)
        } label: {
          Label { Text("Scan in the shop", bundle: .module) } icon: { Image(systemName: "barcode.viewfinder") }
        }
      }
    }
    .sheet(item: $adding) { adding in
      switch adding {
      case .fromPage:
        ShopPageView(projectID: projectID)
      case .typed:
        PurchaseEditorSheet(
          title: Text("New product", bundle: .module), target: .new(projectID), draft: PurchaseDraft())
      }
    }
  }

  private var empty: some View {
    ContentUnavailableView {
      Label { Text("Nothing to buy yet", bundle: .module) } icon: { Image(systemName: "cart") }
    } description: {
      Text("Add products from a shop's website or type them in. In the shop, scan the barcode to check them off.", bundle: .module)
    }
  }

  private func progress(of list: ShoppingList) -> some View {
    Section {
      VStack(alignment: .leading, spacing: Space.m) {
        Text("\(list.bought.count) of \(list.count) bought", bundle: .module)
          .foregroundStyle(.inkSecondary)
        ProgressLine(completed: list.bought.count, total: list.count)
          .accessibilityHidden(true)
      }
    }
    .listRowInsets(EdgeInsets())
    .listRowBackground(Color.clear)
  }

  private func row(_ purchase: Purchase) -> some View {
    let isBought = purchase.remainingQuantity == 0
    return HStack(spacing: Space.m) {
      Button {
        toggle(purchase)
      } label: {
        StepMarker(isBought ? .done : .upcoming)
          .accessibilityHidden(true)
          .frame(minWidth: TouchTarget.minimum, minHeight: TouchTarget.minimum)
          .contentShape(.rect)
      }
      .buttonStyle(.plain)
      .accessibilityLabel(
        isBought ? Text("Put \(purchase.name) back", bundle: .module) : Text("Check off \(purchase.name)", bundle: .module))
      NavigationLink {
        PurchaseView(purchaseID: purchase.id)
      } label: {
        PurchaseRow(purchase: purchase)
      }
    }
    .listRowInsets(EdgeInsets(top: Space.xs, leading: Space.s, bottom: Space.xs, trailing: Space.l))
    .swipeActions {
      Button(role: .destructive) {
        delete(purchase)
      } label: {
        Label { Text("Delete", bundle: .module) } icon: { Image(systemName: "trash") }
      }
    }
    .sensoryFeedback(.success, trigger: isBought) { _, isBought in isBought }
  }

  private func toggle(_ purchase: Purchase) {
    withErrorReporting {
      try database.write { db in
        if purchase.remainingQuantity == 0 {
          try Purchase.putBack(purchase.id, in: db)
        } else {
          try Purchase.checkOff(purchase.id, in: db)
        }
      }
    }
  }

  private func delete(_ purchase: Purchase) {
    withErrorReporting {
      try database.write { db in try Purchase.find(purchase.id).delete().execute(db) }
    }
  }
}

struct PurchaseRow: View {
  let purchase: Purchase
  @Environment(\.dynamicTypeSize) private var dynamicTypeSize

  private var isBought: Bool { purchase.remainingQuantity == 0 }

  private var layout: AnyLayout {
    dynamicTypeSize.isAccessibilitySize
      ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.xs))
      : AnyLayout(HStackLayout(spacing: Space.m))
  }

  var body: some View {
    layout {
      VStack(alignment: .leading, spacing: 2) {
        Text(purchase.name)
          .foregroundStyle(isBought ? .inkSecondary : .ink)
        if !purchase.brand.isEmpty {
          Text(purchase.brand)
            .font(.subheadline)
            .foregroundStyle(.inkSecondary)
        }
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      DimensionText(DimensionValue(isBought ? purchase.quantity : purchase.remainingQuantity, of: purchase.unit))
        .opacity(isBought ? 0.6 : 1)
        .layoutPriority(1)
    }
    .accessibilityElement(children: .combine)
  }
}
#endif
