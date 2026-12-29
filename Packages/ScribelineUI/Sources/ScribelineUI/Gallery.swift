import SwiftUI

struct Gallery: View {
    private let measured = DimensionValue("2413", unit: "mm", source: "Laser", isConfirmed: true)
    private let scanned = DimensionValue("2.45", unit: "m", source: "Room scan", isConfirmed: false)

    var body: some View {
        VStack(alignment: .leading, spacing: Space.xl) {
            VStack(alignment: .leading, spacing: Space.m) {
                Text(verbatim: "Living room floor")
                    .font(.title2.bold())
                    .foregroundStyle(.ink)
                ProgressLine(completed: 4, total: 12)
                Text(verbatim: "Next: lay the first row")
                    .font(.subheadline)
                    .foregroundStyle(.inkSecondary)
            }
            .card()

            DimensionHero("Niche, width at the bottom", value: measured)
                .card()
            DimensionHero("Niche, width at the top", value: scanned)
                .card()
            DimensionHero("Niche, depth", value: nil, isActive: true)
                .card()

            VStack(spacing: 0) {
                MeasurementRow("Window wall", value: measured)
                Divider()
                MeasurementRow("Door wall", value: scanned)
                Divider()
                MeasurementRow("Ceiling height", value: nil)
            }
            .card()

            VStack(spacing: 0) {
                StepRow("Check that the subfloor is dry", state: .done, isFirst: true)
                StepRow("Lay the underlay", detail: "17.6 m²", state: .done)
                StepRow("Lay the first row", detail: "Leave 10 mm to the wall", state: .current)
                StepRow("Lay the remaining rows", state: .upcoming)
                StepRow("Fit the skirting boards", state: .blocked, isLast: true)
            }
            .card()

            Callout(.stop, title: "Ask a professional first", message: "This wall may be load-bearing.")
            Callout(.note, title: "Scan values are estimates", message: "Measure again before you cut.")

            VStack(spacing: Space.s) {
                Button {} label: { Text(verbatim: "Done") }
                    .buttonStyle(.mainAction)
                Button {} label: { Text(verbatim: "Add a photo") }
                    .buttonStyle(.sideAction)
                Button {} label: { Text(verbatim: "Not available") }
                    .buttonStyle(.mainAction)
                    .disabled(true)
            }
        }
        .padding(Space.l)
        .background(.canvas)
    }
}

#Preview("Light") {
    ScrollView { Gallery() }
}

#Preview("Dark") {
    ScrollView { Gallery() }
        .preferredColorScheme(.dark)
}

#Preview("Large text") {
    ScrollView { Gallery() }
        .dynamicTypeSize(.accessibility2)
}
