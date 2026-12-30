# ScribelineUI

The shared look of Scribeline: colours, spacing and SwiftUI components. It depends only on `ScribelineCore`. Open the previews in `Gallery.swift` to see everything at once.

## Rules

1. **Red means "here, now".** `laser` marks the current step, the live measurement or a safety stop, and nothing else. Buttons and the app tint use `action` and `ink`, so a red button always means delete.
2. **Solid is certain, dashed is not.** Confirmed values and finished steps have solid lines. Estimates and open steps have dashed ones. Estimates also carry `≈` and a label, so nothing depends on colour alone.
3. **Numbers lead.** The dimension is the largest text on the screen.
4. **One main action per screen**, at the bottom, inside `mainActionBar`.
5. **Standard controls first.** Use `List`, `NavigationStack`, `Form` and `ContentUnavailableView` as they are. Use this package only for what they do not cover. Give every `List` and `Form` `.scrollContentBackground(.hidden)`, `.background(.canvas)` and `Color.surface` rows. Give switches `.tint(.green)`, because `ink` is nearly white in dark mode, like their knob.

## Colours

| Name | Use |
| --- | --- |
| `canvas` | Screen background |
| `surface` | Cards and rows |
| `sunken` | Fields, chips, quiet buttons |
| `hairline` | Separators and outlines |
| `mark` | Open steps, estimates, inactive lines |
| `ink`, `inkSecondary` | Text |
| `action`, `onAction` | Main button and its label, solid lines |
| `laser` | Red lines and markers |
| `laserText`, `laserSoft` | Red text and its background |

They work as `Color.ink` and as `.foregroundStyle(.ink)`, and adapt to dark mode and increased contrast.

## Components

| Component | Use |
| --- | --- |
| `DimensionValue` | What the other components show: number, unit, source and whether it is confirmed. Create it from a `MeasuredLength`, which picks the unit and rounds estimates to whole centimetres. For calculated values and quantities, pass the text yourself |
| `DimensionHero` | The one measurement a screen is about; `isActive` while it is being measured |
| `DimensionText`, `DimensionLine`, `SourceLabel` | Its parts, for plans and custom layouts |
| `MeasurementRow` | A measurement in a list |
| `StepRow` | A checklist step on the scribe line, with an optional dimension |
| `StepMarker` | Its marker alone, for a project card |
| `ProgressLine` | Progress of a project |
| `Callout` | A safety stop or a note |
| `.buttonStyle(.mainAction)`, `.buttonStyle(.sideAction)` | Large and quiet buttons |
| `.mainActionBar { }` | Main action at the bottom of a screen |
| `.card()` | A surface with padding and rounded corners |

Spacing is in `Space`, corner radii in `Radius`, touch sizes in `TouchTarget`. Text parameters are plain strings, so callers localise them.

`StepRow` draws a line that continues in the next row. Stack the rows in a `VStack(spacing: 0)`, or in a `List` set `.listRowSeparator(.hidden)` and `.listRowInsets(.vertical, 0)` on the row and `.environment(\.defaultMinListRowHeight, 0)` on the list. Without the last one the line has a gap below short rows.

```swift
ScrollView {
    DimensionHero(measured.label, value: DimensionValue(measured))
        .card()
        .padding(Space.l)
}
.background(.canvas)
.mainActionBar {
    Button("Done") { finish() }
}
```
