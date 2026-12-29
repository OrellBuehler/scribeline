#if os(iOS)
import ScribelineStore
import ScribelineUI
import SwiftUI

struct PurchaseView: View {
  @FetchOne private var purchase: Purchase?
  @Dependency(\.defaultDatabase) private var database
  @Environment(\.dismiss) private var dismiss
  @State private var isEditing = false
  @State private var isDeleting = false

  init(purchaseID: Purchase.ID) {
    _purchase = FetchOne(Purchase.where { $0.id.eq(purchaseID) }, animation: .default)
  }

  var body: some View {
    ScrollView {
      if let purchase {
        VStack(spacing: Space.l) {
          VStack(alignment: .leading, spacing: Space.xl) {
            PurchaseSummary(purchase: purchase)
            PurchaseAmount(purchase: purchase)
          }
          .card()
          VStack(alignment: .leading, spacing: Space.l) {
            PurchaseDetails(purchase: purchase)
            if let link = purchase.link {
              Link(destination: link) {
                Label {
                  if purchase.shop.isEmpty {
                    Text("Open the shop page", bundle: .module)
                  } else {
                    Text("Open at \(purchase.shop)", bundle: .module)
                  }
                } icon: {
                  Image(systemName: "safari")
                }
              }
              .buttonStyle(.sideAction)
            }
          }
          .card()
        }
        .padding(Space.l)
      }
    }
    .background(.canvas)
    .navigationTitle(Text("Product", bundle: .module))
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Menu {
          Button {
            isEditing = true
          } label: {
            Label { Text("Edit", bundle: .module) } icon: { Image(systemName: "pencil") }
          }
          Button(role: .destructive) {
            isDeleting = true
          } label: {
            Label { Text("Delete", bundle: .module) } icon: { Image(systemName: "trash") }
          }
        } label: {
          Label { Text("More", bundle: .module) } icon: { Image(systemName: "ellipsis") }
        }
      }
    }
    .mainActionBar {
      if let purchase {
        Button {
          toggle(purchase)
        } label: {
          if purchase.remainingQuantity == 0 {
            Text("Put back on the list", bundle: .module)
          } else {
            Text("Check off", bundle: .module)
          }
        }
      }
    }
    .sheet(isPresented: $isEditing) {
      if let purchase {
        PurchaseEditorSheet(
          title: Text("Edit product", bundle: .module), target: .existing(purchase), draft: PurchaseDraft(purchase))
      }
    }
    .confirmationDialog(
      Text("Delete this product from the list?", bundle: .module), isPresented: $isDeleting, titleVisibility: .visible
    ) {
      Button(role: .destructive, action: delete) { Text("Delete", bundle: .module) }
    }
    .onChange(of: purchase == nil) { _, isGone in
      if isGone { dismiss() }
    }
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

  private func delete() {
    guard let purchase else { return }
    withErrorReporting {
      try database.write { db in try Purchase.find(purchase.id).delete().execute(db) }
    }
  }
}
#endif
