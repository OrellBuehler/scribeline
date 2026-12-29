#if os(iOS)
import ScribelineStore
import ScribelineUI
import SwiftUI

struct PurchaseEditor: View {
  enum Target {
    case new(Project.ID)
    case existing(Purchase)
  }

  let target: Target
  let product: Product?
  let pageText: String
  let onSave: (Purchase) -> Void

  @Dependency(\.defaultDatabase) private var database
  @State private var opened: PurchaseDraft
  @State private var draft: PurchaseDraft
  @State private var isReading = false
  @FocusState private var focus: PurchaseDraft.Field?

  init(
    _ target: Target, draft: PurchaseDraft, product: Product? = nil, pageText: String = "",
    onSave: @escaping (Purchase) -> Void
  ) {
    self.target = target
    self.product = product
    self.pageText = pageText
    self.onSave = onSave
    _opened = State(initialValue: draft)
    _draft = State(initialValue: draft)
  }

  private var units: [String] {
    Amount.units.contains(draft.unit) ? Amount.units : Amount.units + [draft.unit]
  }

  private var currencies: [String] {
    var codes = ["CHF", "EUR"]
    for code in [Locale.autoupdatingCurrent.currency?.identifier, draft.currency].compactMap(\.self) where !codes.contains(code) {
      codes.append(code)
    }
    return codes
  }

  var body: some View {
    let problems = draft.problems
    Form {
      Section {
        TextField(text: $draft.name, axis: .vertical) { Text("Name", bundle: .module) }
          .focused($focus, equals: .name)
        HStack(spacing: Space.s) {
          Text("Amount", bundle: .module)
            .foregroundStyle(.ink)
            .accessibilityHidden(true)
          Spacer(minLength: Space.m)
          TextField(text: $draft.quantity, prompt: Text(verbatim: "1")) { Text("Amount", bundle: .module) }
            .focused($focus, equals: .quantity)
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.trailing)
            .font(.title3.weight(.semibold).monospacedDigit())
            .frame(minWidth: 60, maxWidth: 120)
          Picker(selection: $draft.unit) {
            ForEach(units, id: \.self) { unit in
              Text(verbatim: Amount.unitName(unit, for: Amount.parse(draft.quantity) ?? 2)).tag(unit)
            }
          } label: {
            Text("Unit", bundle: .module)
          }
          .labelsHidden()
          .fixedSize()
        }
        .frame(minHeight: TouchTarget.minimum)
        if case .existing(let purchase) = target, purchase.boughtQuantity > 0 {
          field(Text("Already bought", bundle: .module), text: $draft.bought)
            .focused($focus, equals: .bought)
            .keyboardType(.decimalPad)
        }
      } footer: {
        if isReading {
          Label {
            Text("Reading details from the page…", bundle: .module)
          } icon: {
            ProgressView()
          }
        } else if !problems.isDisjoint(with: [.quantity, .bought]), focus != .quantity, focus != .bought {
          Text("The amount is not a number.", bundle: .module)
        }
      }
      .listRowBackground(Color.surface)

      Section {
        field(Text("Shop", bundle: .module), text: $draft.shop)
        HStack(spacing: Space.s) {
          Text("Price", bundle: .module)
            .accessibilityHidden(true)
          Spacer(minLength: Space.m)
          TextField(text: $draft.price, prompt: Text(0, format: .number.precision(.fractionLength(2)))) { Text("Price", bundle: .module) }
            .focused($focus, equals: .price)
            .keyboardType(.decimalPad)
            .multilineTextAlignment(.trailing)
            .monospacedDigit()
          Picker(selection: $draft.currency) {
            ForEach(currencies, id: \.self) { Text(verbatim: $0).tag($0) }
          } label: {
            Text("Currency", bundle: .module)
          }
          .labelsHidden()
          .fixedSize()
        }
        field(Text("Link", bundle: .module), text: $draft.link)
          .focused($focus, equals: .link)
          .keyboardType(.URL)
          .textInputAutocapitalization(.never)
          .autocorrectionDisabled()
      } footer: {
        if problems.contains(.price), focus != .price {
          Text("The price is not a number.", bundle: .module)
        } else if problems.contains(.link), focus != .link {
          Text("The link is not a web address.", bundle: .module)
        }
      }
      .listRowBackground(Color.surface)

      Section {
        field(Text("Brand", bundle: .module), text: $draft.brand)
        field(Text("Article number", bundle: .module), text: $draft.articleNumber)
          .autocorrectionDisabled()
        field(Text("Barcode", bundle: .module), text: $draft.barcode)
          .focused($focus, equals: .barcode)
          .keyboardType(.numberPad)
        TextField(text: $draft.details, axis: .vertical) { Text("Details", bundle: .module) }
          .lineLimit(2...)
      } header: {
        Text("To find it in the shop", bundle: .module)
      } footer: {
        if problems.contains(.barcode), focus != .barcode {
          Text("This is not a valid barcode. Enter all 8, 12 or 13 digits under the bars.", bundle: .module)
        } else if draft.barcode.isEmpty {
          Text("You can leave the barcode empty. The app learns it when you scan the product for the first time.", bundle: .module)
        }
      }
      .listRowBackground(Color.surface)
    }
    .scrollContentBackground(.hidden)
    .scrollDismissesKeyboard(.interactively)
    .background(.canvas)
    .toolbar {
      ToolbarItem(placement: .confirmationAction) {
        Button(action: save) {
          Label { Text("Save", bundle: .module) } icon: { Image(systemName: "checkmark") }
        }
        .disabled(!problems.isEmpty)
      }
    }
    .task { await readPage() }
    .onAppear { if draft.name.isEmpty { focus = .name } }
  }

  private func field(_ label: Text, text: Binding<String>) -> some View {
    LabeledContent {
      TextField(text: text, prompt: Text(verbatim: "–")) { label }
        .multilineTextAlignment(.trailing)
    } label: {
      label.accessibilityHidden(true)
    }
  }

  private func readPage() async {
    guard let product, !pageText.isEmpty else { return }
    isReading = true
    let refined = await product.refined(with: pageText)
    if !Task.isCancelled { draft.adopt(PurchaseDraft(refined), over: PurchaseDraft(product)) }
    isReading = false
  }

  private func save() {
    withErrorReporting {
      let saved = try database.write { [draft, opened, target] db in
        switch target {
        case .new(let projectID): try draft.add(to: projectID, in: db)
        case .existing(let purchase): try draft.save(purchase.id, openedWith: opened, in: db)
        }
      }
      guard let saved else { return }
      if let url = product?.imageURL {
        Task { [database] in await addPicture(from: url, to: saved.id, in: database) }
      }
      onSave(saved)
    }
  }
}

struct PurchaseEditorSheet: View {
  let title: Text
  let target: PurchaseEditor.Target
  let draft: PurchaseDraft
  var onSave: (Purchase) -> Void = { _ in }

  @Environment(\.dismiss) private var dismiss

  var body: some View {
    NavigationStack {
      PurchaseEditor(target, draft: draft) {
        onSave($0)
        dismiss()
      }
      .navigationTitle(title)
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) { CancelButton() }
      }
    }
  }
}

struct CancelButton: View {
  @Environment(\.dismiss) private var dismiss

  var body: some View {
    Button(role: .cancel) {
      dismiss()
    } label: {
      Label { Text("Cancel", bundle: .module) } icon: { Image(systemName: "xmark") }
    }
  }
}
#endif
