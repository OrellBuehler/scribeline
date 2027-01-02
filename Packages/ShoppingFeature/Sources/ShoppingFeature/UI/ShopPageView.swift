#if os(iOS)
import Diagnostics
import ScribelineStore
import ScribelineUI
import SwiftUI
import WebKit

struct ShopPageView: View {
  private struct Found: Hashable {
    let id = UUID()
    let product: Product
    let text: String

    static func == (one: Self, other: Self) -> Bool { one.id == other.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
  }

  private enum Problem {
    case noLink, noPage
  }

  let projectID: Project.ID

  @Environment(\.dismiss) private var dismiss
  @State private var page = WebPage()
  @State private var address = ""
  @State private var isOpen = false
  @State private var problem: Problem?
  @State private var product: Product?
  @State private var found: Found?
  @FocusState private var isTyping: Bool

  var body: some View {
    NavigationStack {
      Group {
        if isOpen {
          shop
        } else {
          start
        }
      }
      .navigationTitle(Text("From a shop page", bundle: .module))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { CancelButton() }
        if isOpen {
          ToolbarItem(placement: .primaryAction) {
            Button {
              page.stopLoading()
              isOpen = false
              product = nil
            } label: {
              Label { Text("Other link", bundle: .module) } icon: { Image(systemName: "link") }
            }
          }
        }
      }
      .navigationDestination(item: $found) { found in
        PurchaseEditor(
          .new(projectID), draft: PurchaseDraft(found.product), product: found.product, pageText: found.text
        ) { _ in dismiss() }
        .navigationTitle(Text("New product", bundle: .module))
        .navigationBarTitleDisplayMode(.inline)
      }
    }
  }

  private var start: some View {
    Form {
      Section {
        TextField(text: $address, prompt: Text(verbatim: "www.shop.ch/…")) { Text("Link", bundle: .module) }
          .focused($isTyping)
          .keyboardType(.URL)
          .textContentType(.URL)
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
          .submitLabel(.go)
          .onSubmit(open)
        PasteButton(payloadType: String.self) { texts in
          address = texts.first ?? ""
          open()
        }
        .buttonBorderShape(.capsule)
      } footer: {
        switch problem {
        case .noLink:
          Text("This is not a link. It should look like www.shop.ch/product.", bundle: .module)
        case .noPage:
          Text("This page could not be opened. Check the link and your connection.", bundle: .module)
        case nil:
          Text("Copy the link of a product in Safari or in the shop's app, or open the shop's website and look for it here.", bundle: .module)
        }
      }
      .listRowBackground(Color.surface)
    }
    .scrollContentBackground(.hidden)
    .background(.canvas)
    .mainActionBar {
      Button(action: open) { Text("Open", bundle: .module) }
        .disabled(URL(shopLink: address) == nil)
    }
    .onAppear { isTyping = true }
  }

  private var shop: some View {
    WebView(page)
      .overlay(alignment: .top) {
        if page.isLoading {
          ProgressView(value: page.estimatedProgress)
        }
      }
      .mainActionBar {
        VStack(alignment: .leading, spacing: Space.m) {
          if let product {
            VStack(alignment: .leading, spacing: 2) {
              Text(product.name)
                .font(.headline)
                .foregroundStyle(.ink)
                .lineLimit(2)
              Text(verbatim: product.shop)
                .font(.subheadline)
                .foregroundStyle(.inkSecondary)
            }
            .accessibilityElement(children: .combine)
          }
          Button(action: add) {
            if product?.isFromProductData == false {
              Text("Add this page as a product", bundle: .module)
            } else {
              Text("Add this product", bundle: .module)
            }
          }
            .disabled(product == nil)
        }
        .card()
      }
      .task { await watch() }
  }

  private func open() {
    guard let url = URL(shopLink: address) else {
      problem = .noLink
      return
    }
    isTyping = false
    problem = nil
    isOpen = true
    Task {
      do {
        for try await _ in page.load(URLRequest(url: url)) {}
      } catch WebPage.NavigationError.failedProvisionalNavigation(let error) where (error as? URLError)?.code != .cancelled {
        Log.shopping.error("shop page can't be opened", error)
        isOpen = false
        problem = .noPage
      } catch {
        Log.shopping.debug("shop page stopped loading: \(error)")
      }
    }
  }

  private func watch() async {
    while !Task.isCancelled {
      if let content = await page.content() { product = Product(content) }
      try? await Task.sleep(for: .seconds(1))
    }
  }

  private func add() {
    Task {
      guard let content = await page.content(includingText: true), let product = Product(content) else { return }
      found = Found(product: product, text: content.text ?? "")
    }
  }
}

extension WebPage {
  func content(includingText: Bool = false) async -> PageContent? {
    let result = try? await callJavaScript(
      PageContent.script, arguments: ["includingText": includingText], contentWorld: .defaultClient)
    guard let json = result as? String else { return nil }
    return try? JSONDecoder().decode(PageContent.self, from: Data(json.utf8))
  }
}
#endif
