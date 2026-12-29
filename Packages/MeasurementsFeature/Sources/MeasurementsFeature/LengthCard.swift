import MeasurementInput
import ScribelineStore
import ScribelineUI
import SwiftUI

struct LengthCard: View {
  @Binding var draft: MeasurementDraft
  let laser: LaserConnection
  @State private var showsLaser = false
  @FocusState private var isTyping: Bool
  @ScaledMetric(relativeTo: .largeTitle) private var numberSize: CGFloat = 56

  var body: some View {
    VStack(alignment: .leading, spacing: Space.m) {
      TextField(text: $draft.entry.text, prompt: Text(verbatim: "0").foregroundStyle(.mark)) {
        Text("Length", bundle: .module)
      }
      .font(.system(size: numberSize, weight: .semibold))
      .monospacedDigit()
      .minimumScaleFactor(0.4)
      .foregroundStyle(.ink)
      .keyboardType(.decimalPad)
      .focused($isTyping)

      DimensionLine(isConfirmed: draft.source.status == .confirmed, isActive: laser.state == .ready)

      Text(hint)
        .font(.subheadline.monospacedDigit())
        .foregroundStyle(isRefused ? .laserText : .inkSecondary)

      Picker(selection: $draft.entry.unit) {
        ForEach(LengthUnit.allCases, id: \.self) { unit in
          Text(verbatim: unit.symbol).tag(unit)
        }
      } label: {
        Text("Unit", bundle: .module)
      }
      .pickerStyle(.segmented)

      Button { showsLaser = true } label: {
        Label { Text(laserTitle) } icon: { Image(systemName: "dot.radiowaves.left.and.right") }
      }
      .buttonStyle(.sideAction)

      if let laserNote {
        Text(laserNote)
          .font(.footnote)
          .foregroundStyle(.inkSecondary)
      }
    }
    .card()
    .sheet(isPresented: $showsLaser) { LaserView(laser: laser) }
    .toolbar {
      ToolbarItemGroup(placement: .keyboard) {
        Spacer()
        Button { isTyping = false } label: { Text("Done", bundle: .module) }
      }
    }
    .onAppear { laser.resume() }
    .onDisappear { laser.stopSearching() }
    .onChange(of: laser.readingCount) {
      guard let value = laser.lastValue else { return }
      draft.entry.take(value)
      isTyping = false
    }
    .sensoryFeedback(.success, trigger: laser.readingCount)
  }

  private var isRefused: Bool {
    switch draft.entry.result {
    case .success, .failure(.empty): false
    case .failure: true
    }
  }

  private var hint: String {
    switch draft.entry.result {
    case .success(let length):
      LengthUnit.allCases
        .filter { $0 != draft.entry.unit }
        .map { "\(length.plainText(in: $0))\u{00A0}\($0.symbol)" }
        .joined(separator: " · ")
    case .failure(.empty):
      String(localized: "Type the length or use a laser.", bundle: .module)
    case .failure(.unreadable):
      String(
        localized: "This is not a length in \(draft.entry.unit.symbol). The finest step is 0.1 mm.",
        bundle: .module
      )
    case .failure(.outOfRange):
      String(localized: "Lengths go from 0.1 mm to 1000 m.", bundle: .module)
    }
  }

  private var laserTitle: String {
    switch laser.state {
    case .ready: String(localized: "Press the button on the laser", bundle: .module)
    case .searching, .connecting: String(localized: "Looking for your laser", bundle: .module)
    case .asleep: String(localized: "Laser out of reach", bundle: .module)
    default: String(localized: "Use a laser measure", bundle: .module)
    }
  }

  private var laserNote: String? {
    switch laser.problem {
    case .otherMode:
      return String(localized: "The laser is in another mode. Switch it to single length.", bundle: .module)
    case .damaged:
      return String(localized: "The last value arrived damaged. Measure again.", bundle: .module)
    case nil:
      break
    }
    guard let value = draft.entry.laserValue, value.deviceName != nil else { return nil }
    return switch value.edge {
    case .front:
      String(localized: "Measured from the front edge of the laser. Compare it with the display.", bundle: .module)
    case .back:
      String(localized: "Measured from the back edge of the laser. Compare it with the display.", bundle: .module)
    case .tripod:
      String(localized: "Measured from the tripod thread of the laser. Compare it with the display.", bundle: .module)
    case .unknown, nil:
      String(localized: "The laser did not say which edge it measured from. Compare it with the display.", bundle: .module)
    }
  }
}
