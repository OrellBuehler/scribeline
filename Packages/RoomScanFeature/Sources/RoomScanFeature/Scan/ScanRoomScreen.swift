import AVFoundation
import Diagnostics
import RoomPlanning
import ScribelineStore
import ScribelineUI
import SwiftUI

struct ScanRoomScreen: View {
  let room: Room
  let drawInstead: () -> Void

  @State private var scan: ScanProgress?
  @State private var kept: ScanProgress?
  @State private var isCameraOff = false
  @State private var failure: String?
  @Dependency(\.defaultDatabase) private var database
  @Environment(\.dismiss) private var dismiss
  @Environment(\.openURL) private var openURL
  @Environment(\.scenePhase) private var scenePhase

  init(room: Room, drawInstead: @escaping () -> Void, scan: ScanProgress? = nil) {
    self.room = room
    self.drawInstead = drawInstead
    _scan = State(initialValue: scan)
  }

  private var isKept: Bool { kept != nil && kept === scan }
  private var showsCamera: Bool { scan?.phase == .scanning || scan?.phase == .processing }

  var body: some View {
    NavigationStack {
      ZStack {
        switch scan?.phase {
        case nil: ScanTips()
        case .scanning, .processing: camera
        case .failed(let message): failed(message)
        case .done(let imported, _): ScanReview(imported: imported, room: room, stoppedEarly: scan?.stoppedEarly)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(.canvas)
      .navigationTitle(showsCamera ? Text(verbatim: "") : Text("Scan the room", bundle: .module))
      .navigationBarTitleDisplayMode(.inline)
      .toolbar {
        ToolbarItem(placement: .cancellationAction) {
          if !isKept {
            Button { dismiss() } label: { Text("Cancel", bundle: .module) }
          }
        }
      }
      .mainActionBar { actions }
      .alert(Text("The camera is off", bundle: .module), isPresented: $isCameraOff) {
        Button {
          if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) }
        } label: {
          Text("Open Settings", bundle: .module)
        }
        Button(role: .cancel) {} label: { Text("Not now", bundle: .module) }
      } message: {
        Text("Allow the camera in Settings to scan a room.", bundle: .module)
      }
      .alert(
        Text("This did not work", bundle: .module),
        isPresented: Binding { failure != nil } set: { if !$0 { failure = nil } }
      ) {
        Button {} label: { Text("OK", bundle: .module) }
      } message: {
        Text(failure ?? "")
      }
    }
    .onChange(of: scenePhase) { if scenePhase == .background { scan?.stop() } }
    .onChange(of: scan?.phase) {
      guard room.shape == nil, kept == nil, case .done(let imported, let files) = scan?.phase else { return }
      if save(imported, files) { kept = scan }
    }
    .onChange(of: scan?.phase == .scanning) { _, isScanning in
      UIApplication.shared.isIdleTimerDisabled = isScanning
    }
    .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
  }

  @ViewBuilder private var camera: some View {
    if let scan {
      RoomCamera(scan: scan, isFinished: scan.phase == .processing)
        .id(ObjectIdentifier(scan))
        .ignoresSafeArea()
        .overlay(alignment: .bottom) {
          ScanCard(scan: scan)
            .padding(Space.l)
        }
    }
  }

  private func failed(_ message: Message) -> some View {
    ContentUnavailableView {
      Label { Text(message.title) } icon: { Image(systemName: "exclamationmark.triangle") }
    } description: {
      Text(message.details)
    }
  }

  @ViewBuilder private var actions: some View {
    switch scan?.phase {
    case nil:
      Button { start() } label: { Text("Start the scan", bundle: .module) }
    case .scanning:
      Button { scan?.stop() } label: { Text("Finish the scan", bundle: .module) }
    case .processing:
      EmptyView()
    case .failed:
      Button { start() } label: { Text("Scan again", bundle: .module) }
      Button {
        dismiss()
        drawInstead()
      } label: {
        Text("Draw it by hand", bundle: .module)
      }
      .buttonStyle(.sideAction)
    case .done(let imported, let files):
      Button {
        if isKept || save(imported, files) { dismiss() }
      } label: {
        Text("Keep this plan", bundle: .module)
      }
      Button { start() } label: { Text("Scan again", bundle: .module) }
        .buttonStyle(.sideAction)
    }
  }

  private func start() {
    Task {
      let isAllowed = await AVCaptureDevice.requestAccess(for: .video)
      Log.scan.info("start, camera allowed: \(isAllowed), RoomPlan supported: \(RoomScan.isSupported)")
      if isAllowed {
        scan = ScanProgress()
      } else {
        isCameraOff = true
      }
    }
  }

  private func save(_ imported: ImportedScan, _ files: ScanFiles) -> Bool {
    let state = imported.state(for: room)
    do {
      try database.write { try RoomPlanStore.create(state, for: room, scan: files, in: $0) }
      Log.scan.info("scan saved")
      return true
    } catch {
      Log.scan.error("scan not saved", error)
      failure = error.localizedDescription
      return false
    }
  }
}

extension ImportedScan {
  func state(for room: Room) -> RoomPlanState {
    RoomPlanState(projectID: room.projectID, roomID: room.id, draft: shape, isScanned: true)
  }
}

struct ScanTips: View {
  @ScaledMetric private var iconWidth = 24.0

  var body: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: Space.l) {
        VStack(alignment: .leading, spacing: Space.l) {
          tip("lightbulb", text("Turn on the lights and open the curtains."))
          tip("door.left.hand.closed", text("Close the doors, so the room next door stays out of the plan."))
          tip("figure.walk", text("Walk slowly along the walls until you are back at the start."))
          tip("timer", text("Keep it under five minutes. Rooms up to 9 × 9 m work best."))
        }
        .card()
        Callout(
          .note,
          title: text("A scan gives estimates"),
          message: text("They are good for planning. Measure with a tape or a laser before you cut.")
        )
      }
      .padding(Space.l)
    }
  }

  private func tip(_ symbol: String, _ message: String) -> some View {
    Label { Text(message) } icon: {
      Image(systemName: symbol).foregroundStyle(.inkSecondary).frame(width: iconWidth)
    }
      .foregroundStyle(.ink)
  }
}

struct ScanCard: View {
  let scan: ScanProgress

  var body: some View {
    HStack(spacing: Space.l) {
      if scan.phase == .processing {
        ProgressView()
        Text("Making the plan…", bundle: .module)
          .font(.headline)
      } else {
        if !scan.found.wallLines.isEmpty {
          WallsFound(room: scan.found)
            .frame(width: 88, height: 88)
        }
        VStack(alignment: .leading, spacing: Space.xs) {
          Text(summary)
            .font(.headline)
            .monospacedDigit()
          Text("A scan gives estimates. Measure before you cut.", bundle: .module)
            .font(.footnote)
            .foregroundStyle(.inkSecondary)
        }
      }
    }
    .foregroundStyle(.ink)
    .card()
    .accessibilityElement(children: .combine)
  }

  private var summary: String {
    let found = scan.found
    let (walls, doors, windows) = (found.count(of: .wall), found.count(of: .door), found.count(of: .window))
    var parts = [text("\(walls) walls")]
    if doors > 0 { parts.append(text("\(doors) doors")) }
    if windows > 0 { parts.append(text("\(windows) windows")) }
    return walls == 0 ? text("Point the phone at a wall") : parts.formatted(.list(type: .and, width: .narrow))
  }
}

private struct WallsFound: View {
  let room: ScannedRoom

  var body: some View {
    Canvas { context, size in
      let points = room.wallLines.joined()
      guard let first = points.first else { return }
      let bounds = points.reduce((min: first, max: first)) {
        (Vec2(min($0.min.x, $1.x), min($0.min.y, $1.y)), Vec2(max($0.max.x, $1.x), max($0.max.y, $1.y)))
      }
      let viewport = PlanViewport(fitting: bounds, in: Vec2(size), padding: 6)
      for wall in room.wallLines {
        context.stroke(
          Path(wall.map(viewport.toScreen), isClosed: false), with: .color(.action),
          style: StrokeStyle(lineWidth: 4, lineCap: .round)
        )
      }
    }
    .accessibilityHidden(true)
  }
}

struct ScanReview: View {
  let imported: ImportedScan
  let room: Room
  var stoppedEarly: String?

  @ScaledMetric(relativeTo: .footnote) private var textSize = 13.0

  var body: some View {
    ScrollView {
      VStack(spacing: Space.l) {
        GeometryReader { geometry in
          RoomPlanDrawing(
            state: imported.state(for: room),
            viewport: PlanViewport(
              fitting: imported.shape.bounds, in: Vec2(geometry.size), padding: PlanArt.margin(textSize: textSize)
            ),
            textSize: textSize
          )
        }
        .frame(height: 340)
        .accessibilityElement()
        .accessibilityLabel(Text("Plan of the room, \(imported.shape.walls.count) walls", bundle: .module))
        .card()
        if let stoppedEarly {
          Callout(.note, title: text("The scan stopped early"), message: stoppedEarly)
        }
        ForEach(ScanNote.messages(for: imported.notes, in: imported.shape), id: \.self) { message in
          Callout(.note, title: message.title, message: message.details)
        }
        Callout(
          .note,
          title: text("A scan gives estimates"),
          message: text("They are good for planning. Measure with a tape or a laser before you cut.")
        )
      }
      .padding(Space.l)
    }
  }
}
