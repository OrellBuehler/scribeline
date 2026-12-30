import AVFoundation
import Combine
import RoomPlanning
import ScribelineStore
import ScribelineUI
import SwiftUI

public struct MeasuredPhotoScreen: View {
  public static var isSupported: Bool { DepthCamera.isSupported }

  private enum Phase: Equatable {
    case starting, ready, taking, off
    case failed(Message)
  }

  private let room: Room
  private let measure: (MeasuredLength) -> AnyView

  @State private var camera: DepthCamera?
  @State private var phase = Phase.starting
  @State private var isPaused = false
  @State private var photo: Photo?
  @State private var failure: Message?
  @Dependency(\.defaultDatabase) private var database
  @Environment(\.dismiss) private var dismiss
  @Environment(\.openURL) private var openURL

  public init(room: Room, @ViewBuilder measure: @escaping (MeasuredLength) -> some View) {
    self.room = room
    self.measure = { AnyView(measure($0)) }
  }

  public var body: some View {
    NavigationStack {
      if let photo {
        PhotoLengthsScreen(photoID: photo.id, measure: measure)
          .toolbar {
            ToolbarItem(placement: .confirmationAction) {
              Button { dismiss() } label: { Text("Done", bundle: .module) }
            }
          }
      } else {
        viewfinder
      }
    }
    .task { await start() }
    .onReceive(news(of: AVCaptureSession.wasInterruptedNotification)) { _ in isPaused = true }
    .onReceive(news(of: AVCaptureSession.interruptionEndedNotification)) { _ in isPaused = false }
    .onReceive(news(of: AVCaptureSession.runtimeErrorNotification)) { _ in
      if photo == nil, phase == .ready || phase == .taking { phase = didNotStart }
    }
    .onDisappear { stop() }
  }

  private func news(of name: Notification.Name) -> some Publisher<Notification, Never> {
    NotificationCenter.default.publisher(for: name).receive(on: DispatchQueue.main)
  }

  private var viewfinder: some View {
    Group {
      switch phase {
      case .starting: ProgressView()
      case .ready, .taking: preview
      case .off:
        problem(Message(
          title: text("The camera is off"), details: text("Allow the camera in Settings to take photos.")
        ))
      case .failed(let message): problem(message)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(.canvas)
    .navigationTitle(Text("Photo to measure in", bundle: .module))
    .navigationBarTitleDisplayMode(.inline)
    .toolbar {
      ToolbarItem(placement: .cancellationAction) {
        Button { dismiss() } label: { Text("Cancel", bundle: .module) }
          .disabled(phase == .taking)
      }
    }
    .mainActionBar { actions }
    .alert(
      Text(failure?.title ?? ""),
      isPresented: Binding { failure != nil } set: { if !$0 { failure = nil } }
    ) {
      Button {} label: { Text("OK", bundle: .module) }
    } message: {
      Text(failure?.details ?? "")
    }
  }

  @ViewBuilder private var preview: some View {
    if let camera {
      VStack(spacing: Space.l) {
        CameraPreview(camera: camera)
          .opacity(phase == .taking || isPaused ? 0.4 : 1)
          .accessibilityElement()
          .accessibilityLabel(Text("Camera picture", bundle: .module))
        Callout(
          .note,
          title: isPaused ? text("The camera is paused") : text("Stand 1 to 4 m away"),
          message: isPaused
            ? text("It comes back when no other app uses it and the phone is not too hot.")
            : text("Get both ends of what you want to measure into the picture. Glass and mirrors give no depth.")
        )
        .padding(.horizontal, Space.l)
      }
    }
  }

  private func problem(_ message: Message) -> some View {
    ContentUnavailableView {
      Label { Text(message.title) } icon: { Image(systemName: "camera") }
    } description: {
      Text(message.details)
    }
  }

  @ViewBuilder private var actions: some View {
    switch phase {
    case .ready, .taking:
      Button { take() } label: { Text("Take the photo", bundle: .module) }
        .disabled(phase == .taking || isPaused)
    case .off:
      Button {
        if let settings = URL(string: UIApplication.openSettingsURLString) { openURL(settings) }
      } label: {
        Text("Open Settings", bundle: .module)
      }
    case .failed:
      Button {
        phase = .starting
        Task { await start() }
      } label: {
        Text("Try again", bundle: .module)
      }
    case .starting:
      EmptyView()
    }
  }

  private var didNotStart: Phase {
    .failed(Message(
      title: text("The camera did not start"),
      details: text("Photos to measure in need an iPhone or iPad with LiDAR, and no other app may use the camera.")
    ))
  }

  private func start() async {
    guard phase == .starting else { return }
    guard Self.isSupported else {
      phase = didNotStart
      return
    }
    guard await AVCaptureDevice.requestAccess(for: .video) else {
      phase = .off
      return
    }
    guard !Task.isCancelled else { return }
    let camera = camera ?? DepthCamera()
    self.camera = camera
    do {
      try await camera.start()
      phase = .ready
    } catch {
      phase = didNotStart
    }
  }

  private func stop() {
    Task { [camera] in await camera?.stop() }
  }

  private func take() {
    guard let camera, phase == .ready else { return }
    phase = .taking
    Task {
      do {
        let shot = try await camera.takePhoto()
        photo = try await database.write { [room] in try shot.save(to: room, in: $0) }
        stop()
      } catch {
        guard phase == .taking else { return }
        phase = .ready
        failure = Message(
          title: text("This photo did not work"),
          details: error is DepthCameraError
            ? text("The camera gave no picture with depth. Hold the phone still and try again.")
            : error.localizedDescription
        )
      }
    }
  }
}
