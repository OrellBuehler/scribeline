import Diagnostics
import SwiftUI

struct Failure {
  let message: String

  init(message: String) {
    self.message = message
  }

  init(_ error: any Error) {
    Log.measurements.error("change failed", error)
    message = error.localizedDescription
  }

  init?(_ work: () throws -> Void) {
    do {
      try work()
      return nil
    } catch {
      self.init(error)
    }
  }
}

extension View {
  func alert(_ failure: Binding<Failure?>) -> some View {
    alert(
      Text("This did not work", bundle: .module),
      isPresented: Binding { failure.wrappedValue != nil } set: { if !$0 { failure.wrappedValue = nil } }
    ) {
      Button {} label: { Text("OK", bundle: .module) }
    } message: {
      Text(failure.wrappedValue?.message ?? "")
    }
  }
}
