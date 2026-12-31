import Diagnostics
import ScribelineUI
import SwiftUI

struct DiagnosticsView: View {
  private struct Contents {
    let problems: [LogEntry]
    let everything: [LogEntry]
    let file: URL
  }

  @State private var log: Contents?
  @State private var problem: String?
  @State private var showsAll = false

  private var entries: [LogEntry] {
    (showsAll ? log?.everything : log?.problems) ?? []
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
    let entries = LogFiles.shared.entries()
    return Contents(
      problems: entries.filter { $0.isProblem && $0.area != "system" }.suffix(300).reversed(),
      everything: entries.suffix(300).reversed(),
      file: try LogFiles.shared.export()
    )
  }
}

private struct LogRow: View {
  let entry: LogEntry

  var body: some View {
    VStack(alignment: .leading, spacing: Space.xs) {
      ViewThatFits(in: .horizontal) {
        HStack(spacing: Space.s) {
          area
          Spacer()
          date
        }
        VStack(alignment: .leading, spacing: Space.xs) {
          area
          date
        }
      }
      .font(.footnote)
      .foregroundStyle(.inkSecondary)
      Text(verbatim: entry.message)
        .font(.footnote.monospaced())
        .textSelection(.enabled)
    }
    .accessibilityElement(children: .combine)
  }

  private var area: some View {
    HStack(spacing: Space.s) {
      if entry.isProblem {
        Image(systemName: entry.level == .error ? "xmark.octagon" : "exclamationmark.triangle")
          .accessibilityLabel(entry.level == .error ? Text("Error") : Text("Warning"))
      }
      Text(verbatim: entry.area)
    }
  }

  private var date: some View {
    Text(entry.date, format: .dateTime.day().month().hour().minute().second())
      .monospacedDigit()
      .lineLimit(1)
  }
}
