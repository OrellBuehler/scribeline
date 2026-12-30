import MeasurementInput
import ScribelineStore
import ScribelineUI
import SwiftUI

enum EntryField {
  case label, length, note
}

struct LengthCard: View {
  @Binding var draft: MeasurementDraft
  let laser: LaserConnection
  @FocusState.Binding var focus: EntryField?
  @State private var showsLaser = false
  @ScaledMetric(relativeTo: .largeTitle) private var numberSize: CGFloat = 72

  init(draft: Binding<MeasurementDraft>, laser: LaserConnection, focus: FocusState<EntryField?>.Binding) {
    _draft = draft
    self.laser = laser
    _focus = focus
  }

  var body: some View {
    VStack(alignment: .leading, spacing: Space.m) {
      TextField(text: $draft.label, axis: .vertical) {
        Text("Name, such as “Niche width”", bundle: .module)
      }
      .font(.headline)
      .foregroundStyle(.inkSecondary)
      .focused($focus, equals: .label)

      HStack(alignment: .firstTextBaseline, spacing: Space.s) {
        TextField(text: $draft.entry.text, prompt: Text(verbatim: "0").foregroundStyle(.mark)) {
          Text("Length", bundle: .module)
        }
        .font(.system(size: numberSize, weight: .semibold))
        .monospacedDigit()
        .minimumScaleFactor(0.4)
        .foregroundStyle(.ink)
        .keyboardType(.decimalPad)
        .focused($focus, equals: .length)

        Menu {
          Picker(selection: $draft.entry.unit) {
            ForEach(LengthUnit.allCases, id: \.self) { unit in
              Text(verbatim: unit.symbol).tag(unit)
            }
          } label: {
            Text("Unit", bundle: .module)
          }
        } label: {
          HStack(spacing: Space.xs) {
            Text(verbatim: draft.entry.unit.symbol).font(.title.weight(.medium))
            Image(systemName: "chevron.up.chevron.down").imageScale(.small)
          }
          .foregroundStyle(.inkSecondary)
          .frame(minWidth: TouchTarget.minimum, minHeight: TouchTarget.minimum)
        }
        .accessibilityLabel(Text("Unit", bundle: .module))
        .accessibilityValue(Text(verbatim: draft.entry.unit.symbol))
      }

      DimensionLine(isConfirmed: draft.source.status == .confirmed, isActive: draft.isNew && laser.state == .ready)

      if let measurement = draft.measurement(at: .now) {
        SourceLabel(DimensionValue(measurement))
      }

      Text(hint)
        .font(.subheadline.weight(isRefused ? .semibold : .regular).monospacedDigit())
        .foregroundStyle(isRefused ? .ink : .inkSecondary)

      if let replaced = draft.replaced {
        Divider()
        LabeledContent {
          DimensionText(DimensionValue(replaced))
        } label: {
          Text("Before", bundle: .module).foregroundStyle(.ink)
          Text(replaced.source.name)
        }
      }

      if draft.isNew {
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
    }
    .card()
    .sheet(isPresented: $showsLaser) { LaserView(laser: laser) }
    .onAppear {
      if draft.isNew { laser.resume() }
    }
    .onDisappear { laser.stopSearching() }
    .onChange(of: laser.readingCount) {
      guard draft.isNew, let value = laser.lastValue else { return }
      draft.entry.take(value)
      focus = nil
      showsLaser = false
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
      draft.isNew
        ? String(localized: "Type the length or use a laser.", bundle: .module)
        : String(localized: "Type the length.", bundle: .module)
    case .failure(.unreadable):
      String(
        localized: """
          This is not a length in \(draft.entry.unit.symbol). The finest step is \(LengthEntry.shortest.formatted()).
          """,
        bundle: .module
      )
    case .failure(.outOfRange):
      String(
        localized: """
          Lengths go from \(LengthEntry.shortest.formatted()) to \(LengthEntry.longest.plainText(in: .meters))\u{00A0}m.
          """,
        bundle: .module
      )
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
