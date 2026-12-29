# MeasurementsFeature

Lengths a person enters by hand or takes with a laser measure.

- `MeasurementInput` is the logic without views: typed text, drafts, history and laser drivers.
- `MeasurementsFeature` holds the screens.

## Rules

- Typing always works. No screen needs a laser.
- A value from the laser fills the length field and is saved only when the person taps "Save". Changing the number by hand drops the device and the measuring edge.
- A number read off the display of any laser can be typed in with "Laser" as its source. It has no device and no measuring edge.
- Editing keeps an estimate an estimate. Only "Confirm" and "Measure again" take new values from the laser.
- Confirming an estimate adds a new measurement that points to the old one with `replacesID`. A replacement can only come from a tape or a laser.
- A replacement keeps the room, plan, photo and place of the old value, also when it is edited later. Only what the old value did not have can be added.
- A line drawn on a plan or in a photo belongs to that one page, so such a length has either a plan or a photo, not both.
- A checklist step keeps pointing to the measurement it was linked to. `newest(from:)` follows `replacesID` to the value that counts.
- `Room.shape` is not changed here.

## Laser measures (experimental)

`LaserDriver` describes one device family: Bluetooth service, characteristic, start command and decoder. `LaserConnection` does the Bluetooth work for all of them. The first driver is `BoschGLM5027`, for the Bosch GLM 50-27 C and CG.

Bosch does not publish the protocol. The driver follows hobby projects and recordings:

- [ketan’s ESP32 code](https://gist.github.com/ketan/054e9f4173aa53a04218fc545241f634): service, characteristic and start command
- [CaveSurvey issue 150](https://github.com/lz1asl/CaveSurvey/issues/150): message layout and recordings from a GLM 120 C
- [b4x.com thread 160011](https://www.b4x.com/android/forum/threads/bosch-distance-laser-glm-serie.160011/page-3?amp=1): recordings from a GLM 50 C with known lengths and measuring edges

A measurement is 20 bytes: `C0 55 10`, one byte for mode and measuring edge, a status byte, a two-byte counter, three little-endian 32-bit floats and a CRC-8 (polynomial `A6`, start value `AA`). The first float is the length in metres. In the fourth byte the upper six bits are the mode, where 1 is a single length. The lower two bits are the edge: 0 is the front and 2 is the back in the recordings. Other edge values are shown as "not reported".

In the recordings, the length already includes the edge that is set on the laser, so nothing is added to it.

### To check on a real laser

None of this has run against a device yet. "Share a test report" on the laser screen exports what the app and the laser exchanged, with every message in hex.

1. The app finds a GLM 50-27 C or CG and connects without pairing.
2. The start command makes the laser send a value after each press on its button.
3. The value matches the display for the front edge, the back edge and the tripod thread, and the app names the right edge.
4. Area, volume, continuous and angle mode show the hint to switch to single length.
5. The app reconnects after the laser switched itself off, or after Bluetooth was off, and does not repeat the last value.
