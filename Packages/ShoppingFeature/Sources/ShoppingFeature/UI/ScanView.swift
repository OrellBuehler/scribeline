#if os(iOS)
import AVFoundation
import ScribelineStore
import ScribelineUI
import SwiftUI
import VisionKit

struct ScanView: View {
  private enum Camera {
    case unknown, ready, denied, missing
  }

  @State private var model: ScanModel
  @State private var camera = Camera.unknown
  @State private var isVisible = false
  @State private var isTyping = false
  @State private var typed = ""
  @State private var isAdding = false
  @Environment(\.scenePhase) private var scenePhase
  @Environment(\.openURL) private var openURL

  init(projectID: Project.ID) {
    self.init(model: ScanModel(projectID: projectID))
  }

  init(model: ScanModel) {
    _model = State(wrappedValue: model)
  }

  var body: some View {
    VStack(spacing: 0) {
      cameraArea
        .frame(maxWidth: .infinity, minHeight: 180, maxHeight: .infinity)
        .clipped()
      ViewThatFits(in: .vertical) {
        ScanCard(model: model)
        ScrollView { ScanCard(model: model) }
      }
      .layoutPriority(1)
    }
    .background(.canvas)
    .navigationTitle(Text("Scan", bundle: .module))
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .primaryAction) {
        Button {
          typed = ""
          isTyping = true
        } label: {
          Label { Text("Type the number", bundle: .module) } icon: { Image(systemName: "keyboard") }
        }
      }
    }
    .mainActionBar { actions }
    .alert(Text("Number under the barcode", bundle: .module), isPresented: $isTyping) {
      TextField(text: $typed) { Text("Barcode", bundle: .module) }
        .keyboardType(.numberPad)
      Button(role: .cancel) {
      } label: {
        Text("Cancel", bundle: .module)
      }
      Button {
        model.scan(typed)
      } label: {
        Text("Search", bundle: .module)
      }
      .disabled(Barcode(typed) == nil)
    }
    .sheet(isPresented: $isAdding) {
      PurchaseEditorSheet(
        title: Text("New product", bundle: .module), target: .new(model.projectID),
        draft: PurchaseDraft(barcode: model.barcode)
      ) { model.show($0) }
    }
    .task(id: scenePhase) {
      if scenePhase == .active { await prepareCamera() }
    }
    .onAppear { isVisible = true }
    .onDisappear { isVisible = false }
    .sensoryFeedback(.impact, trigger: model.barcode)
    .sensoryFeedback(.success, trigger: model.checkOffs)
  }

  @ViewBuilder private var cameraArea: some View {
    switch camera {
    case .unknown:
      Color.black
    case .ready:
      BarcodeCamera(isScanning: isVisible && !isAdding && !isTyping) { model.scan($0) }
        .accessibilityLabel(Text("Camera", bundle: .module))
    case .denied:
      ContentUnavailableView {
        Label { Text("No access to the camera", bundle: .module) } icon: { Image(systemName: "camera") }
      } description: {
        Text("Allow the camera in Settings to scan barcodes, or type the number.", bundle: .module)
      } actions: {
        Button {
          if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
        } label: {
          Text("Open Settings", bundle: .module)
        }
      }
    case .missing:
      ContentUnavailableView {
        Label { Text("This device cannot scan", bundle: .module) } icon: { Image(systemName: "barcode") }
      } description: {
        Text("Type the number under the barcode instead.", bundle: .module)
      }
    }
  }

  @ViewBuilder private var actions: some View {
    if let purchase = model.purchase {
      if model.boughtBefore != nil {
        Button(action: model.undo) { Text("Undo", bundle: .module) }
          .buttonStyle(.sideAction)
      }
      if purchase.remainingQuantity == 0 {
        if let next = model.next {
          Button {
            model.show(next)
          } label: {
            Text("Also on your list: \(next.name)", bundle: .module)
          }
          .buttonStyle(.sideAction)
        }
      } else if model.boughtBefore != nil {
        Button {
          model.show(purchase)
        } label: {
          Text("Check off more", bundle: .module)
        }
        .buttonStyle(.sideAction)
      } else {
        Button(action: model.buy) {
          if model.amount == purchase.remainingQuantity {
            Text("Check off", bundle: .module)
          } else {
            Text("Check off \(Amount.text(model.amount, purchase.unit))", bundle: .module)
          }
        }
      }
    } else if model.barcode != nil {
      let open = model.open
      if !open.isEmpty {
        Menu {
          choices(open.filter { $0.barcode == nil })
          let others = open.filter { $0.barcode != nil }
          if !others.isEmpty {
            Section {
              choices(others)
            } header: {
              Text("Replace the barcode of", bundle: .module)
            }
          }
        } label: {
          Text("It is one of my products", bundle: .module)
        }
      }
      if open.isEmpty {
        addButton
      } else {
        addButton.buttonStyle(.sideAction)
      }
    }
  }

  private func choices(_ purchases: [Purchase]) -> some View {
    ForEach(purchases) { purchase in
      Button(purchase.name) { model.link(to: purchase) }
    }
  }

  private var addButton: some View {
    Button {
      isAdding = true
    } label: {
      Text("Add as a new product", bundle: .module)
    }
  }

  private func prepareCamera() async {
    guard DataScannerViewController.isSupported else {
      camera = .missing
      return
    }
    let isAllowed = await AVCaptureDevice.requestAccess(for: .video)
    camera = isAllowed && DataScannerViewController.isAvailable ? .ready : .denied
  }
}

struct ScanCard: View {
  @Bindable var model: ScanModel

  var body: some View {
    VStack(alignment: .leading, spacing: Space.l) {
      if let purchase = model.purchase {
        PurchaseSummary(purchase: purchase)
        PurchaseAmount(purchase: purchase)
        if purchase.remainingQuantity > 1, model.boughtBefore == nil {
          Stepper(value: $model.amount, in: 1...100_000) {
            LabeledContent {
              Text(verbatim: Amount.text(model.amount, purchase.unit))
                .font(.headline.monospacedDigit())
                .foregroundStyle(.ink)
            } label: {
              Text("In the trolley", bundle: .module)
                .foregroundStyle(.inkSecondary)
            }
          }
        }
        PurchaseDetails(purchase: purchase)
      } else if let barcode = model.barcode {
        VStack(alignment: .leading, spacing: Space.xs) {
          Text("Not on your list", bundle: .module)
            .font(.title3.weight(.semibold))
            .foregroundStyle(.ink)
          Text("No product on the list has this barcode yet: \(barcode.digits)", bundle: .module)
            .foregroundStyle(.inkSecondary)
        }
      } else {
        VStack(alignment: .leading, spacing: Space.xs) {
          Text("Point the camera at a barcode", bundle: .module)
            .font(.title3.weight(.semibold))
            .foregroundStyle(.ink)
          Group {
            if model.checksOff {
              Text("Products on your list are checked off right away.", bundle: .module)
            } else {
              Text("You see how much you need and can check it off.", bundle: .module)
            }
          }
          .foregroundStyle(.inkSecondary)
        }
      }
    }
    .card()
    .padding(Space.l)
  }
}
#endif
