import Foundation

func describe(_ error: any Error, depth: Int = 0) -> String {
  let type = String(reflecting: type(of: error))
  let swiftError = error
  let error = error as NSError
  guard error.domain != type else { return "\(type) \(swiftError)" }
  let info = error.userInfo
  var parts = ["\(error.domain) \(error.code)", error.localizedDescription]
  for key in ["NSLocalizedFailureReason", "NSDebugDescription", "ServerErrorDescription"] {
    if let text = info[key] as? String, !parts.contains(text) { parts.append(text) }
  }
  if let seconds = info["CKRetryAfter"] as? Double { parts.append("retry after \(seconds) s") }

  guard depth < 4 else { return parts.joined(separator: ", ") }
  let causes = [info[NSUnderlyingErrorKey]].compactMap { $0 as? any Error }
    + (info["NSMultipleUnderlyingErrorsKey"] as? [any Error] ?? [])
  parts += causes.map { "caused by [\(describe($0, depth: depth + 1))]" }
  if let partial = info["CKPartialErrors"] as? [AnyHashable: any Error] {
    let counts = Dictionary(grouping: partial.values) { describe($0, depth: depth + 1) }.mapValues(\.count)
    parts += counts.sorted { $0.key < $1.key }.prefix(10).map { "\($0.value) × [\($0.key)]" }
  }
  return parts.joined(separator: ", ")
}
