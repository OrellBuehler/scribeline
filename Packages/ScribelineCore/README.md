# ScribelineCore

The types every other package shares. Each `@Table` type is one database table, so what a view shows is what gets stored and synced.

## Measurements

- `Length` holds whole tenths of a millimetre. Use `Length(checking:in:)` for values from sensors and devices, because it returns `nil` for anything that is not a usable number. Use `Length(parsing:defaultUnit:)` for typed text. It refuses text with more decimals than the unit can store, because `1.234` in millimetres is more likely 1234.
- `MeasurementSource` decides whether a value is estimated or confirmed. Only tape and laser are confirmed. Nothing estimated may reach a cut list.
- `MeasuredLength.formatted()` puts `≈` in front of estimated values. `Length.formatted()` does not know the source, so prefer the first one in the interface.
- `MeasurementPlacement.ceilingHeight` counts for every level wall of the room that has no height measurement of its own.
- `replacesID` points from a new measurement to the one it replaces.

## Coordinates

- `RoomPoint`: seen from above, x to the right and y down, like RoomPlan's x and z.
- `RoomShape.walls` run clockwise seen from above. Each wall ends where the next one starts, so the outline is always closed. Heights at both ends describe a sloped ceiling, and `heightBreaks` the kinks between them, sorted by distance from the start.
- `Opening.offset` counts from the start of its wall.
- `PagePoint`: PDF points or image pixels, origin at the top left.
- One `ScaleReference` alone is not enough to measure on a plan. PlansFeature compares `scale` with `scaleCheck` first.

## Rules for tables

iCloud sync sets these limits:

- One foreign key per table at most, pointing to its owner. Sharing a project later only works that way. Other links, such as `roomID` on a step, are plain columns that the store cleans up.
- Once a version is released, no column or table is renamed or removed. New columns are optional or have a default.
- No unique columns besides the primary key.
- An enum that is stored conforms to `StoredEnum`, so an older app version can still read a value it does not know. It reads the fallback, so save edits with `update { $0.name = … }` instead of writing the whole row back. Otherwise the fallback overwrites the newer value on every device.
- IDs inside a JSON column are uppercase and ID columns are lowercase. SQL that compares them needs `lower(…)`.
- `Draft` has no public initializer. Use the initializer of the type itself, which creates the ID.
- Large data goes into a `StoredFile`, not into a column.
