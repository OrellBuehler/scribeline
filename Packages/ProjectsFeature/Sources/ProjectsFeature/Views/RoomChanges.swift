import Foundation
import ScribelineStore
import SwiftUI

struct RoomForm: Identifiable {
  let id = UUID()
  let room: Room?
  let projectID: Project.ID
}

extension View {
  func editsRoom(_ form: Binding<RoomForm?>) -> some View {
    modifier(EditRoom(form: form))
  }

  func deletesRoom(_ room: Binding<Room?>) -> some View {
    modifier(DeleteRoom(room: room))
  }
}

private struct EditRoom: ViewModifier {
  @Binding var form: RoomForm?
  @State private var name = ""
  @Dependency(\.defaultDatabase) private var database

  func body(content: Content) -> some View {
    content.alert(
      form?.room == nil ? "Add a room" : "Rename room",
      isPresented: Binding { form != nil } set: { if !$0 { form = nil } },
      presenting: form
    ) { form in
      TextField("Name", text: $name)
      Button("Save") { save(form) }
      Button("Cancel", role: .cancel) {}
    }
    .onChange(of: form?.id) {
      if let form { name = form.room?.name ?? "" }
    }
  }

  private func save(_ form: RoomForm) {
    let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !name.isEmpty else { return }
    withErrorReporting {
      try database.write { db in
        if let room = form.room {
          try Room.find(room.id).update { $0.name = name }.execute(db)
        } else {
          try Room.add(name: name, projectID: form.projectID, in: db)
        }
      }
    }
  }
}

private struct DeleteRoom: ViewModifier {
  @Binding var room: Room?
  @Dependency(\.defaultDatabase) private var database

  func body(content: Content) -> some View {
    content.alert(
      "Delete “\(room?.name ?? "")”?",
      isPresented: Binding { room != nil } set: { if !$0 { room = nil } },
      presenting: room
    ) { room in
      Button("Delete room", role: .destructive) {
        withErrorReporting {
          try database.write { try Room.find(room.id).delete().execute($0) }
        }
      }
      Button("Cancel", role: .cancel) {}
    } message: { _ in
      Text("Its plan and scan are deleted too. Steps in this room stay.")
    }
  }
}
