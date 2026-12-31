import Diagnostics
import ScribelineUI
import SwiftUI

struct DiagnosticsView: View {
  private struct Contents {
    let entries: [LogEntry]
    let file: URL
  }

  @State private var log: Contents?
  @State private var problem: String?
  @State private var showsAll = false

  private var entries: [LogEntry] {
    Array((log?.entries ?? []).reversed().filter { showsAll || $0.isProblem }.prefix(500))
  }

  var body: some View {
    List {
      Section {
        Text("Scribeline writes down what happens in the app and what goes wrong. The log stays on this iPhone until you share it. It leaves out the names, notes and pictures of your projects.")
          .font(.subheadline)
          .foregroundStyle(.inkSecondary)
        if let problem {
          Label(problem, systemImage: "exclamationmark.triangle")
        }
      }
      .listRowBackground(Color.surface)

      Section {
        if log != nil, entries.isEmpty {
          Text("No warnings or errors")
            .foregroundStyle(.inkSecondary)
        }
        ForEach(Array(entries.enumerated()), id: \.offset) { LogRow(entry: $0.element) }
      } header: {
        Picker("Show", selection: $showsAll) {
          Text("Problems").tag(false)
          Text("Everything").tag(true)
        }
        .pickerStyle(.segmented)
        .textCase(nil)
        .padding(.bottom, Space.s)
      }
      .listRowBackground(Color.surface)
    }
    .foregroundStyle(.ink)
    .scrollContentBackground(.hidden)
    .background(.canvas)
    .overlay {
      if log == nil, problem == nil { ProgressView() }
    }
    .mainActionBar {
      if let log {
        ShareLink(item: log.file) { Text("Share the log") }
      } else {
        Button("Share the log") {}
          .disabled(true)
      }
    }
    .navigationTitle("Diagnostics")
    .navigationBarTitleDisplayMode(.inline)
    .task {
      do {
        log = try await Self.read()
      } catch {
        problem = error.localizedDescription
      }
    }
  }

  @concurrent private static func read() async throws -> Contents {
    await SystemLog.shared.copyProblems()
    return Contents(entries: LogFiles.shared.entries(), file: try LogFiles.shared.export())
  }
}

private struct LogRow: View {
  let entry: LogEntry

  var body: some View {
    VStack(alignment: .leading, spacing: Space.xs) {
      HStack(spacing: Space.s) {
        if entry.isProblem {
          Image(systemName: entry.level == .error ? "xmark.octagon" : "exclamationmark.triangle")
            .accessibilityLabel(entry.level == .error ? Text("Error") : Text("Warning"))
        }
        Text(verbatim: entry.area)
        Spacer()
        Text(entry.date, format: .dateTime.day().month().hour().minute().second())
          .monospacedDigit()
      }
      .font(.footnote)
      .foregroundStyle(.inkSecondary)
      Text(verbatim: entry.message)
        .font(.footnote.monospaced())
        .textSelection(.enabled)
    }
    .accessibilityElement(children: .combine)
  }
}
