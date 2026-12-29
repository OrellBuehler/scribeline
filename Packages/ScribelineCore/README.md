# ScribelineCore

The types every other package shares. Each `@Table` type is one database table, so what a view shows is what gets stored and synced.

## Measurements

- `Length` holds whole tenths of a millimetre. Use `Length(checking:in:)` for values from sensors and devices, because it returns `nil` for anything that is not a usable number. Use `Length(parsing:defaultUnit:)` for typed text.
- `MeasurementSource` decides whether a value is estimated or confirmed. Only tape and laser are confirmed. Nothing estimated may reach a cut list.
- `MeasuredLength.formatted()` puts `≈` in front of estimated values. `Length.formatted()` does not know the source, so prefer the first one in the interface.
- `replacesID` points from a new measurement to the one it replaces.

## Coordinates

- `RoomPoint`: seen from above, x to the right and y down, like RoomPlan's x and z.
- `RoomShape.walls` run clockwise seen from above. Each wall ends where the next one starts, so the outline is always closed. Heights at both ends describe a sloped ceiling.
- `Opening.offset` counts from the start of its wall.
- `PagePoint`: PDF points or image pixels, origin at the top left.

## Rules for tables

iCloud sync sets these limits:

- One foreign key per table at most, pointing to its owner. Sharing a project later only works that way. Other links, such as `roomID` on a step, are plain columns that the store cleans up.
- Once a version is released, no column or table is renamed or removed. New columns are optional or have a default.
- No unique columns besides the primary key.
- An enum that is stored conforms to `StoredEnum`, so an older app version can still read a value it does not know.
- Large data goes into a `StoredFile`, not into a column.
