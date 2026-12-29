import SwiftUI

struct Failure {
  let message: String

  init?(_ work: () throws -> Void) {
    do {
      try work()
      return nil
    } catch {
      message = error.localizedDescription
    }
  }
}

extension View {
  func alert(_ failure: Binding<Failure?>) -> some View {
    alert(
      Text("This could not be saved", bundle: .module),
      isPresented: Binding { failure.wrappedValue != nil } set: { if !$0 { failure.wrappedValue = nil } }
    ) {
      Button {} label: { Text("OK", bundle: .module) }
    } message: {
      Text(failure.wrappedValue?.message ?? "")
    }
  }
}
