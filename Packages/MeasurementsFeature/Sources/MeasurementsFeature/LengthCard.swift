import MeasurementInput
import ScribelineUI
import SwiftUI

struct LengthCard: View {
    @Binding var entry: LengthEntry
    let laser: LaserConnection
    @State private var showsLaser = false
    @FocusState private var isTyping: Bool
    @ScaledMetric(relativeTo: .largeTitle) private var numberSize: CGFloat = 56

    var body: some View {
        VStack(alignment: .leading, spacing: Space.m) {
            TextField(text: $entry.text, prompt: Text(verbatim: "0").foregroundStyle(.mark)) {
                Text("Length", bundle: .module)
            }
            .font(.system(size: numberSize, weight: .semibold))
            .monospacedDigit()
            .minimumScaleFactor(0.4)
            .foregroundStyle(.ink)
            .keyboardType(.decimalPad)
            .focused($isTyping)

            DimensionLine(isConfirmed: isValid, isActive: laser.state == .ready)

            Text(hint)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(isRefused ? .laserText : .inkSecondary)

            Picker(selection: $entry.unit) {
                ForEach(LengthUnit.allCases, id: \.self) { unit in
                    Text(verbatim: unit.rawValue).tag(unit)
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
            guard let reading = laser.lastReading else { return }
            entry.take(reading)
            isTyping = false
        }
        .sensoryFeedback(.success, trigger: laser.readingCount)
    }

    private var isValid: Bool {
        if case .success = entry.result { true } else { false }
    }

    private var isRefused: Bool {
        switch entry.result {
        case .success, .failure(.empty): false
        case .failure: true
        }
    }

    private var hint: String {
        switch entry.result {
        case .success(let length):
            LengthUnit.allCases
                .filter { $0 != entry.unit }
                .map { unit in
                    let number = unit.text(
                        tenthsOfMillimetre: length,
                        decimalSeparator: Locale.current.decimalSeparator ?? "."
                    )
                    return "\(number) \(unit.rawValue)"
                }
                .joined(separator: " · ")
        case .failure(.empty):
            String(localized: "Type the length or use a laser.", bundle: .module)
        case .failure(.notANumber):
            String(localized: "This is not a length.", bundle: .module)
        case .failure(.tooPrecise(let unit)):
            String(
                localized: "This is finer than 0.1 mm. Check the unit, \(unit.rawValue) is selected.",
                bundle: .module
            )
        case .failure(.zero):
            String(localized: "The length has to be more than zero.", bundle: .module)
        case .failure(.tooLong):
            String(localized: "Lengths go up to 1000 m.", bundle: .module)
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
        guard let reading = entry.reading else { return nil }
        return switch reading.edge {
        case .front:
            String(localized: "Measured from the front edge of the laser. Compare it with the display.", bundle: .module)
        case .back:
            String(localized: "Measured from the back edge of the laser. Compare it with the display.", bundle: .module)
        case nil:
            String(localized: "The laser did not say which edge it measured from. Compare it with the display.", bundle: .module)
        }
    }
}
